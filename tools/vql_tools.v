module tools

import json2 as json
import vql.core
import vql.sim

struct GateInput {
	op      string
	targets []int
}

// run_vql_simulate_circuit simulates a bounded quantum circuit using `vql.sim` (statevector <= 14 qubits, stabilizer <= 100 qubits).
pub fn run_vql_simulate_circuit(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['backend', 'n_qubits', 'preset', 'gates', 'shots', 'seed'])!

	backend := if bv := obj['backend'] {
		strict_string(bv, 'backend')!.to_lower()
	} else {
		'statevector'
	}
	if backend !in ['statevector', 'stabilizer'] {
		return error('vql_simulate_circuit: unsupported backend `${backend}` (expected statevector or stabilizer)')
	}

	nq_val := obj['n_qubits'] or { return error('vql_simulate_circuit: missing required field `n_qubits`') }
	n_qubits := strict_int(nq_val, 'n_qubits')!
	max_q := if backend == 'statevector' {
		policy.max_statevector_qubits
	} else {
		policy.max_stabilizer_qubits
	}
	if n_qubits < 1 || n_qubits > max_q {
		return error('vql_simulate_circuit: n_qubits=${n_qubits} exceeds `${backend}` cap [1, ${max_q}]')
	}

	shots := if sv := obj['shots'] {
		strict_int(sv, 'shots')!
	} else {
		0
	}
	if shots < 0 || shots > policy.max_shots {
		return error('vql_simulate_circuit: shots (${shots}) must be in 0..${policy.max_shots}')
	}

	seed := if sdv := obj['seed'] {
		u64(strict_int(sdv, 'seed')!)
	} else {
		u64(42)
	}

	preset := if pv := obj['preset'] {
		strict_string(pv, 'preset')!.to_lower()
	} else {
		''
	}

	mut circ := core.new_circuit(n_qubits, 0)!
	if preset != '' {
		match preset {
			'bell' {
				if n_qubits < 2 {
					return error('vql_simulate_circuit: preset `bell` requires n_qubits >= 2')
				}
				circ.h(0)!
				circ.cx(0, 1)!
			}
			'ghz' {
				circ.h(0)!
				for q in 1 .. n_qubits {
					circ.cx(0, q)!
				}
			}
			else {
				return error('vql_simulate_circuit: unknown preset `${preset}` (expected bell or ghz)')
			}
		}
	}

	if gv := obj['gates'] {
		gates_arr := strict_array(gv, 'gates')!
		if gates_arr.len > policy.max_circuit_gates {
			return error('vql_simulate_circuit: gate count (${gates_arr.len}) exceeds max_circuit_gates (${policy.max_circuit_gates})')
		}
		for idx, item in gates_arr {
			g := parse_gate_input(item, idx)!
			apply_parsed_gate(mut circ, g, backend)!
		}
	}

	cfg := sim.SimulationConfig{
		use_seed:         true
		seed:             seed
		respect_host_mem: true
	}

	if backend == 'statevector' {
		mut sv := sim.simulate_statevector(circ, cfg)!
		probs := sv.probabilities()
		mut top_states := []json.Any{}
		for idx, p in probs {
			if p > 1e-9 && top_states.len < 32 {
				top_states << json.Any({
					'basis_index': json.Any(idx)
					'probability': json.Any(p)
				})
			}
		}
		mut resp := {
			'backend':       json.Any('statevector')
			'n_qubits':      json.Any(n_qubits)
			'gate_count':    json.Any(circ.ops.len)
			'norm':          json.Any(sv.norm())
			'nonzero_count': json.Any(probs.filter(it > 1e-12).len)
			'top_states':    json.Any(top_states)
		}
		if shots > 0 {
			counts := sv.sample(shots)!
			mut count_map := map[string]json.Any{}
			for k, v in counts {
				count_map[k] = json.Any(v)
			}
			resp['sample_counts'] = json.Any(count_map)
		}
		return json.encode(resp)
	}

	tableau, _ := sim.simulate_stabilizer(circ, cfg)!
	gens := tableau.stabilizer_generators()
	mut preview := []string{}
	limit := if gens.len < 16 { gens.len } else { 16 }
	for i in 0 .. limit {
		preview << gens[i]
	}
	return json.encode({
		'backend':            json.Any('stabilizer')
		'n_qubits':           json.Any(n_qubits)
		'gate_count':         json.Any(circ.ops.len)
		'generator_count':    json.Any(gens.len)
		'generators_preview': json.Any(preview.map(json.Any(it)))
	})
}

fn parse_gate_input(item json.Any, idx int) !GateInput {
	m := strict_object(item, 'gates[${idx}]')!
	op_val := m['op'] or { return error('vql_simulate_circuit: gates[${idx}] missing `op`') }
	op := strict_string(op_val, 'gates[${idx}].op')!.to_lower()
	t_val := m['targets'] or {
		return error('vql_simulate_circuit: gates[${idx}] missing `targets`')
	}
	t_arr := strict_array(t_val, 'gates[${idx}].targets')!
	mut targets := []int{cap: t_arr.len}
	for ti, tv in t_arr {
		targets << strict_int(tv, 'gates[${idx}].targets[${ti}]')!
	}
	return GateInput{
		op:      op
		targets: targets
	}
}

fn apply_parsed_gate(mut circ core.Circuit, g GateInput, backend string) ! {
	match g.op {
		'h' {
			require_arity(g, 1)!
			circ.h(g.targets[0])!
		}
		'x' {
			require_arity(g, 1)!
			circ.x(g.targets[0])!
		}
		'y' {
			require_arity(g, 1)!
			circ.y(g.targets[0])!
		}
		'z' {
			require_arity(g, 1)!
			circ.z(g.targets[0])!
		}
		's' {
			require_arity(g, 1)!
			circ.s(g.targets[0])!
		}
		'sdg' {
			require_arity(g, 1)!
			circ.sdg(g.targets[0])!
		}
		't' {
			if backend == 'stabilizer' {
				return error('vql_simulate_circuit: non-Clifford gate `t` rejected on stabilizer backend')
			}
			require_arity(g, 1)!
			circ.t(g.targets[0])!
		}
		'tdg' {
			if backend == 'stabilizer' {
				return error('vql_simulate_circuit: non-Clifford gate `tdg` rejected on stabilizer backend')
			}
			require_arity(g, 1)!
			circ.tdg(g.targets[0])!
		}
		'cx' {
			require_arity(g, 2)!
			circ.cx(g.targets[0], g.targets[1])!
		}
		'cz' {
			require_arity(g, 2)!
			circ.cz(g.targets[0], g.targets[1])!
		}
		'cy' {
			require_arity(g, 2)!
			circ.cy(g.targets[0], g.targets[1])!
		}
		'swap' {
			require_arity(g, 2)!
			circ.swap(g.targets[0], g.targets[1])!
		}
		'ccx' {
			if backend == 'stabilizer' {
				return error('vql_simulate_circuit: non-Clifford gate `ccx` rejected on stabilizer backend')
			}
			require_arity(g, 3)!
			circ.ccx(g.targets[0], g.targets[1], g.targets[2])!
		}
		else {
			return error('vql_simulate_circuit: unsupported gate `${g.op}`')
		}
	}
}

fn require_arity(g GateInput, expected int) ! {
	if g.targets.len != expected {
		return error('vql_simulate_circuit: gate `${g.op}` requires ${expected} target qubits, got ${g.targets.len}')
	}
}
