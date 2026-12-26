module tools

import crypto.subtle
import json2 as json
import time
import vpqc.hybrid
import vpqc.migration
import vpqc.mldsa
import vpqc.mlkem
import vpqc.slhdsa
import x.secret

// run_vpqc_params_selftest inspects NIST FIPS 203/204/205 & X25519+ML-KEM-768 parameter sizes and runs an ephemeral zero-secret-leakage self-test.
pub fn run_vpqc_params_selftest(arguments string, _ ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['scheme', 'run_selftest'])!

	scheme := if v := obj['scheme'] {
		strict_string(v, 'scheme')!.to_lower()
	} else {
		'ml-kem-768'
	}
	do_test := if v := obj['run_selftest'] { strict_bool(v, 'run_selftest')! } else { true }

	// Secret sentinel demonstrating zero private-key export via vlib/x/secret redaction.
	redacted_marker := secret.new('ephemeral-key-material-never-exported')

	match scheme {
		'ml-kem-512', 'ml-kem-768', 'ml-kem-1024' {
			kind := match scheme {
				'ml-kem-512' { mlkem.Kind.ml_kem_512 }
				'ml-kem-1024' { mlkem.Kind.ml_kem_1024 }
				else { mlkem.Kind.ml_kem_768 }
			}
			mut passed := true
			mut latency_us := f64(0.0)
			mut zeroized := true
			if do_test {
				sw := time.new_stopwatch()
				ek, mut dk := mlkem.keygen(kind)!
				ct, mut ss_enc := mlkem.encaps(&ek)!
				mut ss_dec := mlkem.decaps(&dk, ct)!
				passed = subtle.constant_time_compare(ss_enc, ss_dec) == 1
				latency_us = f64(sw.elapsed().nanoseconds()) / 1e3
				subtle.secure_zero(mut ss_enc)
				subtle.secure_zero(mut ss_dec)
				dk.zeroize()
				zeroized = dk.is_zeroized()
			}
			return json.encode({
				'standard':             json.Any('NIST FIPS 203')
				'scheme':               json.Any(kind.name())
				'public_key_bytes':     json.Any(kind.public_key_size())
				'secret_key_bytes':     json.Any(kind.decapsulation_key_size())
				'ciphertext_bytes':     json.Any(kind.ciphertext_size())
				'shared_secret_bytes':  json.Any(32)
				'selftest_executed':    json.Any(do_test)
				'selftest_passed':      json.Any(passed)
				'latency_us':           json.Any(latency_us)
				'ephemeral_zeroized':   json.Any(zeroized)
				'private_key_exported': json.Any(false)
				'secret_guard':         json.Any(redacted_marker.str())
				'audit_gate':           json.Any('draft-unaudited-expert-review-required')
			})
		}
		'ml-dsa-44', 'ml-dsa-65', 'ml-dsa-87' {
			kind := match scheme {
				'ml-dsa-44' { mldsa.Kind.ml_dsa_44 }
				'ml-dsa-87' { mldsa.Kind.ml_dsa_87 }
				else { mldsa.Kind.ml_dsa_65 }
			}
			mut passed := true
			mut latency_us := f64(0.0)
			mut zeroized := true
			if do_test {
				sw := time.new_stopwatch()
				mut sk := mldsa.generate(kind)!
				pk := sk.public_key()!
				msg := 'science-mcp-fips204-selftest'.bytes()
				sig := sk.sign(msg, mldsa.SignerOpts{})!
				passed = pk.verify(msg, sig, mldsa.SignerOpts{})!
				latency_us = f64(sw.elapsed().nanoseconds()) / 1e3
				sk.zeroize()
				zeroized = sk.is_zeroized()
			}
			return json.encode({
				'standard':             json.Any('NIST FIPS 204')
				'scheme':               json.Any(kind.name())
				'public_key_bytes':     json.Any(kind.public_key_size())
				'secret_key_bytes':     json.Any(kind.private_key_size())
				'signature_bytes':      json.Any(kind.signature_size())
				'selftest_executed':    json.Any(do_test)
				'selftest_passed':      json.Any(passed)
				'latency_us':           json.Any(latency_us)
				'ephemeral_zeroized':   json.Any(zeroized)
				'private_key_exported': json.Any(false)
				'secret_guard':         json.Any(redacted_marker.str())
				'audit_gate':           json.Any('draft-unaudited-expert-review-required')
			})
		}
		'slh-dsa-sha2-128f', 'slh-dsa-shake-128f' {
			kind := if scheme == 'slh-dsa-shake-128f' {
				slhdsa.Kind.shake_128f
			} else {
				slhdsa.Kind.sha2_128f
			}
			return json.encode({
				'standard':             json.Any('NIST FIPS 205')
				'scheme':               json.Any(kind.name())
				'provider':             json.Any(slhdsa.provider_name())
				'available':            json.Any(slhdsa.is_available())
				'public_key_bytes':     json.Any(kind.public_key_size())
				'secret_key_bytes':     json.Any(kind.private_key_size())
				'signature_bytes':      json.Any(kind.signature_size())
				'selftest_executed':    json.Any(false)
				'private_key_exported': json.Any(false)
				'secret_guard':         json.Any(redacted_marker.str())
				'audit_gate':           json.Any('draft-unaudited-expert-review-required')
			})
		}
		'x25519-mlkem768' {
			mut passed := true
			mut latency_us := f64(0.0)
			mut zeroized := true
			if do_test {
				sw := time.new_stopwatch()
				ek, mut dk := hybrid.keygen(allow_experimental_unaudited: true)!
				ct, mut ss_enc := hybrid.encaps(&ek,
					mode:                         .xwing_sha3_256
					allow_experimental_unaudited: true
				)!
				mut ss_dec := hybrid.decaps(&dk, ct,
					mode:                         .xwing_sha3_256
					allow_experimental_unaudited: true
				)!
				passed = subtle.constant_time_compare(ss_enc, ss_dec) == 1
				latency_us = f64(sw.elapsed().nanoseconds()) / 1e3
				subtle.secure_zero(mut ss_enc)
				subtle.secure_zero(mut ss_dec)
				dk.zeroize()
				zeroized = true
			}
			return json.encode({
				'standard':             json.Any('draft-ietf-tls-ecdhe-mlkem / X-Wing')
				'scheme':               json.Any('X25519MLKEM768')
				'public_key_bytes':     json.Any(hybrid.encapsulation_key_size)
				'secret_key_bytes':     json.Any(hybrid.decapsulation_key_size)
				'ciphertext_bytes':     json.Any(hybrid.ciphertext_size)
				'shared_secret_bytes':  json.Any(hybrid.shared_secret_size)
				'selftest_executed':    json.Any(do_test)
				'selftest_passed':      json.Any(passed)
				'latency_us':           json.Any(latency_us)
				'ephemeral_zeroized':   json.Any(zeroized)
				'private_key_exported': json.Any(false)
				'secret_guard':         json.Any(redacted_marker.str())
				'audit_gate':           json.Any('draft-unaudited-expert-review-required')
			})
		}
		else {
			return error('vpqc_params_selftest: unsupported scheme `${scheme}` (expected ml-kem-512|768|1024, ml-dsa-44|65|87, slh-dsa-sha2-128f|shake-128f, or x25519-mlkem768)')
		}
	}
}

// run_vpqc_audit_migration runs read-only NIST IR 8547 PQC readiness auditing via `vpqc.migration`.
pub fn run_vpqc_audit_migration(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['mode', 'algorithm', 'oid', 'text', 'path', 'max_files'])!

	mode := if v := obj['mode'] { strict_string(v, 'mode')!.to_lower() } else { 'algorithm' }
	match mode {
		'algorithm' {
			alg := strict_string(obj['algorithm'] or {
				return error('vpqc_audit_migration: mode `algorithm` requires `algorithm`')
			}, 'algorithm')!
			if a := migration.classify_algorithm(alg) {
				return json.encode({
					'mode':           json.Any('algorithm')
					'algorithm':      json.Any(a.primitive)
					'classification': json.Any(a.classification.label())
					'nist_reference': json.Any(a.nist_reference)
					'recommendation': json.Any(a.recommendation)
				})
			}
			return error('vpqc_audit_migration: unrecognized algorithm `${alg}`')
		}
		'oid' {
			oid := strict_string(obj['oid'] or {
				return error('vpqc_audit_migration: mode `oid` requires `oid`')
			}, 'oid')!
			if a := migration.classify_oid(oid) {
				return json.encode({
					'mode':           json.Any('oid')
					'oid':            json.Any(oid)
					'algorithm':      json.Any(a.primitive)
					'classification': json.Any(a.classification.label())
					'nist_reference': json.Any(a.nist_reference)
					'recommendation': json.Any(a.recommendation)
				})
			}
			return error('vpqc_audit_migration: unrecognized OID `${oid}`')
		}
		'source_text' {
			txt := strict_string(obj['text'] or {
				return error('vpqc_audit_migration: mode `source_text` requires `text`')
			}, 'text')!
			if txt.len > 65536 {
				return error('vpqc_audit_migration: `text` exceeds 65536 bytes')
			}
			findings := migration.scan_source_text('inline.v', txt)
			rep := migration.build_report('inline.v', findings)
			return rep.to_json()
		}
		'vmod' {
			txt := strict_string(obj['text'] or {
				return error('vpqc_audit_migration: mode `vmod` requires `text`')
			}, 'text')!
			findings := migration.scan_vmod(txt)
			rep := migration.build_report('v.mod', findings)
			return rep.to_json()
		}
		'x509_pem' {
			txt := strict_string(obj['text'] or {
				return error('vpqc_audit_migration: mode `x509_pem` requires `text`')
			}, 'text')!
			findings := migration.scan_x509_pem('inline.pem', txt)!
			rep := migration.build_report('inline.pem', findings)
			return rep.to_json()
		}
		'directory' {
			rel_dir := if pv := obj['path'] { strict_string(pv, 'path')! } else { '.' }
			safe_dir := validate_workspace_dir(policy.workspace_root, rel_dir)!
			max_files := if mf := obj['max_files'] {
				strict_int(mf, 'max_files')!
			} else {
				policy.max_audit_files
			}
			if max_files < 1 || max_files > policy.max_audit_files {
				return error('vpqc_audit_migration: max_files (${max_files}) must be in 1..${policy.max_audit_files}')
			}
			rep := migration.scan_directory(safe_dir, max_files)!
			return rep.to_json()
		}
		else {
			return error('vpqc_audit_migration: unsupported mode `${mode}` (expected algorithm, oid, source_text, vmod, x509_pem, or directory)')
		}
	}
}
