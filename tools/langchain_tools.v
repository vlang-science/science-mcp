module tools

import hash.fnv1a
import json2 as json
import langchainv.evals
import langchainv.prompts
import langchainv.telemetry
import x.lsh
import x.secret

fn is_sensitive_key(k string) bool {
	lower := k.to_lower()
	return lower.contains('secret') || lower.contains('token') || lower.contains('password')
		|| lower.contains('api_key') || lower.contains('apikey') || lower.contains('private_key')
}

// run_langchainv_render_prompt validates and deterministically formats a `langchainv.prompts.StringTemplate` with `x.secret` redaction.
pub fn run_langchainv_render_prompt(arguments string, _ ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['template', 'values'])!

	tmpl_str := strict_string(obj['template'] or {
		return error('langchainv_render_prompt: missing required field `template`')
	}, 'template')!
	if tmpl_str.len == 0 || tmpl_str.len > 16384 {
		return error('langchainv_render_prompt: template length (${tmpl_str.len}) must be in 1..16384')
	}

	tmpl := prompts.StringTemplate{
		template: tmpl_str
	}
	vars := tmpl.input_variables()!

	mut safe_values := map[string]json.Any{}
	mut redacted_keys := []string{}
	if vals_any := obj['values'] {
		val_map := strict_object(vals_any, 'values')!
		for k, v in val_map {
			if is_sensitive_key(k) {
				wrapped := secret.new(v.str())
				safe_values[k] = json.Any(wrapped.str())
				redacted_keys << k
			} else {
				safe_values[k] = v
			}
		}
	}

	rendered := tmpl.format(safe_values)!
	return json.encode({
		'input_variables': json.Any(vars.map(json.Any(it)))
		'redacted_keys':   json.Any(redacted_keys.map(json.Any(it)))
		'rendered':        json.Any(rendered)
		'rendered_chars':  json.Any(rendered.len)
	})
}

fn tokenize_doc(doc string) []string {
	mut tokens := []string{}
	mut cur := []u8{}
	for ch in doc.to_lower().bytes() {
		is_alnum := (ch >= `a` && ch <= `z`) || (ch >= `0` && ch <= `9`)
		if is_alnum {
			cur << ch
		} else if cur.len > 0 {
			tokens << cur.bytestr()
			cur.clear()
		}
	}
	if cur.len > 0 {
		tokens << cur.bytestr()
	}
	return tokens
}

fn doc_to_feature_vec(tokens []string) []f64 {
	mut vec := []f64{len: 64}
	for tok in tokens {
		idx := int(fnv1a.sum64_string(tok) % u64(64))
		vec[idx] += 1.0
	}
	return vec
}

// run_langchainv_dedup_similarity scores document similarity and flags near-duplicates using `vlib/x/lsh` (MinHash + SimHash).
pub fn run_langchainv_dedup_similarity(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['documents', 'threshold', 'num_perm'])!

	docs_val := obj['documents'] or {
		return error('langchainv_dedup_similarity: missing required field `documents`')
	}
	docs := strict_string_array(docs_val, 'documents', 2, policy.max_docs)!
	threshold := if v := obj['threshold'] { strict_f64(v, 'threshold')! } else { 0.65 }
	if threshold < 0.0 || threshold > 1.0 {
		return error('langchainv_dedup_similarity: threshold (${threshold}) must be in [0, 1]')
	}
	num_perm := if v := obj['num_perm'] { strict_int(v, 'num_perm')! } else { 64 }
	if num_perm < 8 || num_perm > 256 {
		return error('langchainv_dedup_similarity: num_perm (${num_perm}) must be in 8..256')
	}

	conf := lsh.MinHashConfig{
		num_perm: num_perm
		seed:     42
	}
	mut minhash_sigs := [][]u64{cap: docs.len}
	mut simhashes := []u64{cap: docs.len}
	for doc in docs {
		toks := tokenize_doc(doc)
		sig := lsh.signature_from_items[string](toks, conf, fn (s string) u64 {
			return fnv1a.sum64_string(s)
		})
		minhash_sigs << sig
		simhashes << lsh.simhash(doc_to_feature_vec(toks), 42)
	}

	mut pairs := []json.Any{}
	mut duplicate_pairs := 0
	for i in 0 .. docs.len {
		for j in i + 1 .. docs.len {
			mut eq_count := 0
			for p in 0 .. num_perm {
				if minhash_sigs[i][p] == minhash_sigs[j][p] {
					eq_count++
				}
			}
			mh_sim := f64(eq_count) / f64(num_perm)
			sh_sim := lsh.simhash_similarity(simhashes[i], simhashes[j])
			combined := 0.5 * (mh_sim + sh_sim)
			is_dup := combined >= threshold
			if is_dup {
				duplicate_pairs++
			}
			if pairs.len < 64 {
				pairs << json.Any({
					'i':                  json.Any(i)
					'j':                  json.Any(j)
					'minhash_jaccard':    json.Any(mh_sim)
					'simhash_similarity': json.Any(sh_sim)
					'similarity':         json.Any(combined)
					'is_near_duplicate':  json.Any(is_dup)
				})
			}
		}
	}

	return json.encode({
		'document_count':  json.Any(docs.len)
		'threshold':       json.Any(threshold)
		'duplicate_pairs': json.Any(duplicate_pairs)
		'pairs':           json.Any(pairs)
	})
}

// run_langchainv_eval_trace grades bounded agent outputs via `langchainv.evals` and aggregates secret-redacted OTLP spans via `langchainv.telemetry`.
pub fn run_langchainv_eval_trace(arguments string, _ ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['actual_output', 'expected_output', 'case_insensitive', 'actual_tools',
		'expected_tools', 'strict_order', 'latency_ms', 'max_latency_ms', 'tokens_used', 'max_tokens',
		'span_attributes'])!

	mut checks := []evals.GradeCheck{}
	if act_v := obj['actual_output'] {
		exp_v := obj['expected_output'] or {
			return error('langchainv_eval_trace: `actual_output` requires `expected_output`')
		}
		ci := if civ := obj['case_insensitive'] {
			strict_bool(civ, 'case_insensitive')!
		} else {
			false
		}
		checks << evals.grade_exact_match(strict_string(act_v, 'actual_output')!, strict_string(exp_v,
			'expected_output')!, ci)
	}
	if at_v := obj['actual_tools'] {
		et_v := obj['expected_tools'] or {
			return error('langchainv_eval_trace: `actual_tools` requires `expected_tools`')
		}
		strict_ord := if sv := obj['strict_order'] {
			strict_bool(sv, 'strict_order')!
		} else {
			true
		}
		checks << evals.grade_trajectory(strict_string_array(at_v, 'actual_tools', 0, 64)!,
			strict_string_array(et_v, 'expected_tools', 0, 64)!, strict_ord)
	}
	if lat_v := obj['latency_ms'] {
		max_lat := if ml := obj['max_latency_ms'] {
			i64(strict_int(ml, 'max_latency_ms')!)
		} else {
			i64(1000)
		}
		toks := if tv := obj['tokens_used'] { strict_int(tv, 'tokens_used')! } else { 0 }
		max_toks := if mt := obj['max_tokens'] { strict_int(mt, 'max_tokens')! } else { 4096 }
		checks << evals.grade_budget(i64(strict_int(lat_v, 'latency_ms')!), max_lat, toks, max_toks)
	}

	// Build a secret-redacted OTLP trace span summarizing the evaluation run
	tracer := telemetry.new_tracer(telemetry.TracerConfig{
		service_name: 'science-mcp-eval'
	})!
	span_ctx := tracer.start_span('science_mcp.eval_grade', telemetry.StartSpanOptions{})!
	mut redacted_attr_count := 0
	if attrs_v := obj['span_attributes'] {
		attrs := strict_object(attrs_v, 'span_attributes')!
		for k, v in attrs {
			if is_sensitive_key(k) {
				redacted_attr_count++
				tracer.set_attribute(span_ctx.span_id, k, secret.new(v.str()).str())!
			} else {
				tracer.set_attribute(span_ctx.span_id, k, v.str())!
			}
		}
	}

	mut passed_count := 0
	mut checks_json := []json.Any{cap: checks.len}
	for c in checks {
		if c.passed {
			passed_count++
		}
		checks_json << json.Any({
			'grader': json.Any(c.grader)
			'passed': json.Any(c.passed)
			'score':  json.Any(c.score)
			'reason': json.Any(c.reason)
		})
	}
	all_passed := checks.len > 0 && passed_count == checks.len
	tracer.set_attribute(span_ctx.span_id, 'eval.checks_total', checks.len.str())!
	tracer.set_attribute(span_ctx.span_id, 'eval.checks_passed', passed_count.str())!
	tracer.end_span(span_ctx.span_id, if all_passed {
		telemetry.SpanStatusCode.ok
	} else {
		telemetry.SpanStatusCode.error
	}, if all_passed { 'all checks passed' } else { 'one or more checks failed' })!

	return json.encode({
		'checks_total':        json.Any(checks.len)
		'checks_passed':       json.Any(passed_count)
		'all_passed':          json.Any(all_passed)
		'redacted_attributes': json.Any(redacted_attr_count)
		'checks':              json.Any(checks_json)
		'otlp_span_count':     json.Any(tracer.spans().len)
		'otlp_export_json':    json.Any(tracer.export_otlp_json())
	})
}
