module tools

import crypto.sha256
import json2 as json
import os

fn kahn_topological_sort(node_ids []string, edges [][2]string) ![]string {
	mut in_degree := map[string]int{}
	mut adj := map[string][]string{}
	for id in node_ids {
		in_degree[id] = 0
		adj[id] = []string{}
	}
	for edge in edges {
		src := edge[0]
		dst := edge[1]
		if src !in in_degree {
			return error('dag: edge source `${src}` does not exist')
		}
		if dst !in in_degree {
			return error('dag: edge target `${dst}` does not exist')
		}
		if src == dst {
			return error('dag: self-loop detected on node `${src}`')
		}
		adj[src] << dst
		in_degree[dst] = in_degree[dst] + 1
	}
	mut queue := []string{}
	for id in node_ids {
		if in_degree[id] == 0 {
			queue << id
		}
	}
	mut order := []string{cap: node_ids.len}
	mut head := 0
	for head < queue.len {
		cur := queue[head]
		head++
		order << cur
		for nxt in adj[cur] {
			in_degree[nxt] = in_degree[nxt] - 1
			if in_degree[nxt] == 0 {
				queue << nxt
			}
		}
	}
	if order.len != node_ids.len {
		return error('dag: cycle detected in directed graph (${order.len}/${node_ids.len} nodes resolved)')
	}
	return order
}

// run_studio_notebook_inspect validates and inspects `.vnb.json` or `.ipynb` notebooks (inline JSON or workspace-confined path).
pub fn run_studio_notebook_inspect(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['path', 'notebook_json'])!

	mut raw := ''
	mut source := 'inline'
	if path_v := obj['path'] {
		rel := strict_string(path_v, 'path')!
		safe := validate_workspace_path(policy.workspace_root, rel)!
		if os.file_size(safe) > u64(policy.max_csv_bytes) {
			return error('studio_notebook_inspect: notebook file exceeds size cap')
		}
		raw = os.read_file(safe)!
		source = rel
	} else if json_v := obj['notebook_json'] {
		raw = strict_string(json_v, 'notebook_json')!
		if raw.len == 0 || raw.len > policy.max_csv_bytes {
			return error('studio_notebook_inspect: notebook_json size out of bounds')
		}
	} else {
		return error('studio_notebook_inspect: pass either `path` or `notebook_json`')
	}

	nb := decode_json_object(raw)!
	cells_val := nb['cells'] or {
		return error('studio_notebook_inspect: notebook missing required `cells` array')
	}
	cells_arr := strict_array(cells_val, 'cells')!
	if cells_arr.len > policy.max_notebook_cells {
		return error('studio_notebook_inspect: cell count (${cells_arr.len}) exceeds max_notebook_cells (${policy.max_notebook_cells})')
	}

	is_ipynb := 'nbformat' in nb
	format := if is_ipynb { 'ipynb' } else { 'vnb.json' }
	mut node_ids := []string{cap: cells_arr.len}
	mut edges := [][2]string{}
	mut cell_summaries := []json.Any{cap: cells_arr.len}

	for idx, c_any in cells_arr {
		cm := strict_object(c_any, 'cells[${idx}]')!
		cid := if id_v := cm['id'] {
			strict_string(id_v, 'cells[${idx}].id')!
		} else {
			'cell_${idx}'
		}
		if cid in node_ids {
			return error('studio_notebook_inspect: duplicate cell id `${cid}`')
		}
		node_ids << cid
		kind := if kv := cm['kernel'] {
			kv.str()
		} else if ctv := cm['cell_type'] {
			ctv.str()
		} else {
			'unknown'
		}
		if deps_v := cm['depends_on'] {
			deps := strict_string_array(deps_v, 'cells[${idx}].depends_on', 0, 64)!
			for dep in deps {
				edges << [dep, cid]!
			}
		}
		cell_summaries << json.Any({
			'id':     json.Any(cid)
			'kind':   json.Any(kind)
			'digest': json.Any(sha256.hexhash(json.encode(cm))[..16])
		})
	}

	topo := kahn_topological_sort(node_ids, edges)!
	return json.encode({
		'source':            json.Any(source)
		'format':            json.Any(format)
		'valid':             json.Any(true)
		'cell_count':        json.Any(cells_arr.len)
		'edge_count':        json.Any(edges.len)
		'topological_order': json.Any(topo.map(json.Any(it)))
		'cells':             json.Any(cell_summaries)
	})
}

// run_studio_pipeline_validate validates a visual Studio pipeline DAG, verifies tool bindings, and compiles topological execution stages.
pub fn run_studio_pipeline_validate(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['name', 'nodes', 'edges'])!

	name := if v := obj['name'] { strict_string(v, 'name')! } else { 'untitled-pipeline' }
	nodes_arr := strict_array(obj['nodes'] or {
		return error('studio_pipeline_validate: missing required field `nodes`')
	}, 'nodes')!
	if nodes_arr.len == 0 || nodes_arr.len > policy.max_pipeline_nodes {
		return error('studio_pipeline_validate: node count (${nodes_arr.len}) must be in 1..${policy.max_pipeline_nodes}')
	}

	known_tools := default_tool_names()
	mut node_ids := []string{cap: nodes_arr.len}
	mut node_tools := map[string]string{}
	for idx, n_any in nodes_arr {
		nm := strict_object(n_any, 'nodes[${idx}]')!
		nid := strict_string(nm['id'] or {
			return error('studio_pipeline_validate: nodes[${idx}] missing `id`')
		}, 'nodes[${idx}].id')!
		tname := strict_string(nm['tool'] or {
			return error('studio_pipeline_validate: nodes[${idx}] missing `tool`')
		}, 'nodes[${idx}].tool')!
		if is_forbidden_exec_tool(tname) {
			return error('studio_pipeline_validate: forbidden arbitrary-execution tool `${tname}` rejected')
		}
		if tname !in known_tools {
			return error('studio_pipeline_validate: unknown Science MCP tool `${tname}` on node `${nid}`')
		}
		if nid in node_ids {
			return error('studio_pipeline_validate: duplicate node id `${nid}`')
		}
		node_ids << nid
		node_tools[nid] = tname
	}

	mut edges := [][2]string{}
	if ev := obj['edges'] {
		edges_arr := strict_array(ev, 'edges')!
		if edges_arr.len > policy.max_pipeline_nodes * 4 {
			return error('studio_pipeline_validate: edge count exceeds cap')
		}
		for idx, e_any in edges_arr {
			em := strict_object(e_any, 'edges[${idx}]')!
			src := strict_string(em['from'] or {
				return error('studio_pipeline_validate: edges[${idx}] missing `from`')
			}, 'edges[${idx}].from')!
			dst := strict_string(em['to'] or {
				return error('studio_pipeline_validate: edges[${idx}] missing `to`')
			}, 'edges[${idx}].to')!
			edges << [src, dst]!
		}
	}

	topo := kahn_topological_sort(node_ids, edges)!
	mut stages := []json.Any{cap: topo.len}
	for idx, nid in topo {
		stages << json.Any({
			'step': json.Any(idx + 1)
			'id':   json.Any(nid)
			'tool': json.Any(node_tools[nid])
		})
	}

	return json.encode({
		'pipeline':          json.Any(name)
		'valid':             json.Any(true)
		'node_count':        json.Any(node_ids.len)
		'edge_count':        json.Any(edges.len)
		'sandbox_safe':      json.Any(true)
		'topological_order': json.Any(topo.map(json.Any(it)))
		'stages':            json.Any(stages)
	})
}

// run_studio_template_catalog returns curated starter notebook and pipeline templates across all 10 Vlang Science domains.
pub fn run_studio_template_catalog(arguments string, _ ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['domain'])!
	filter := if v := obj['domain'] { strict_string(v, 'domain')!.to_lower() } else { '' }

	catalog := [
		['vsl', 'vsl-spectral-ode-lab', 'Harmonic ODE + FFT Spectrum + Hypothesis Test',
			'vsl_ode_rk45,vsl_fft_spectrum,vsl_stats_inference', 'ui://vlang-science/vsl'],
		['vtl', 'vtl-svd-autograd-lab', 'Tensor SVD + Autograd Gradcheck + Layer FLOPs',
			'vtl_tensor_stats,vtl_autograd_check,vtl_layer_analyzer', 'ui://vlang-science/vtl'],
		['vdl', 'vdl-dataframe-sketches', 'CSV/Parquet LazyFrame + HLL/SpaceSaving Profile',
			'vdl_query_summary,vdl_filter_aggregate,vdl_profile_sketches', 'ui://vlang-science/vdl'],
		['vql', 'vql-qec-vqe-workbench', 'Noisy Bell Density Matrix + Steane QEC + H2 VQE',
			'vql_simulate_circuit,vql_qec_decode,vql_variational_qis', 'ui://vlang-science/vql'],
		['vpqc', 'vpqc-nist-migration-audit', 'NIST IR 8547 Audit + FIPS 203/204/205 Zero-Secret Check',
			'vpqc_audit_migration,vpqc_params_selftest', 'ui://vlang-science/vpqc'],
		['llama', 'llama-gguf-vram-planner', 'GGUF Header Inspector + GQA KV-Cache Budget',
			'llama_inspect_gguf,llama_memory_budget', 'ui://vlang-science/llm'],
		['langchainv', 'langchainv-eval-lsh-lab', 'Redacted Prompt + LSH Dedup + Eval/OTLP Trace',
			'langchainv_render_prompt,langchainv_dedup_similarity,langchainv_eval_trace',
			'ui://vlang-science/langchain'],
		['vsciml', 'vsciml-pinn-sindy-uq', 'Poisson/Heat PINN + SINDy Discovery + Laplace UQ',
			'vsciml_pinn_1d,vsciml_heat_neural_ode,vsciml_sindy_uq', 'ui://vlang-science/vsciml'],
		['vsim', 'vsim-safe-control-lab', 'Simulation-Only CartPole PID/MPC + DoublePendulum + RL',
			'vsim_step_sim,vsim_robotics_rl', 'ui://vlang-science/vsim'],
		['studio', 'studio-dag-pipeline', 'Multi-Domain Reactive Notebook & DAG Validation',
			'studio_notebook_inspect,studio_pipeline_validate,ecosystem_version_check',
			'ui://vlang-science/workbench'],
	]

	mut items := []json.Any{}
	for entry in catalog {
		if filter != '' && entry[0] != filter {
			continue
		}
		items << json.Any({
			'domain':      json.Any(entry[0])
			'id':          json.Any(entry[1])
			'title':       json.Any(entry[2])
			'tools':       json.Any(entry[3].split(',').map(json.Any(it)))
			'ui_resource': json.Any(entry[4])
		})
	}
	if filter != '' && items.len == 0 {
		return error('studio_template_catalog: unknown domain `${filter}`')
	}
	return json.encode({
		'domain_count':   json.Any(10)
		'template_count': json.Any(items.len)
		'templates':      json.Any(items)
	})
}
