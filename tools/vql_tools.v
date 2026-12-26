module tools

import json2 as json
import vql.algo
import vql.core
import vql.qec
import vql.qis
import vql.sim

struct GateInput {
	op      string
	targets []int
}

// run_vql_simulate_circuit simulates a bounded quantum circuit using `vql.sim` (statevector <= 14 qubits, density_matrix <= 8 qubits, stabilizer <= 100 qubits).
pub fn run_vql_simulate_circuit(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['backend', 'n_qubits', 'preset', 'gates', 'shots', 'seed', 'noise_channel',
		'noise_prob'])!

	backend := if bv := obj['backend'] {
		strict_string(bv, 'backend')!.to_lower()
	} else {
		'statevector'
	}
	if backend !in ['statevector', 'stabilizer', 'density_matrix'] {
		return error('vql_simulate_circuit: unsupported backend `${backend}` (expected statevector, density_matrix, or stabilizer)')
	}

	nq_val := obj['n_qubits'] or {
		return error('vql_simulate_circuit: missing required field `n_qubits`')
	}
	n_qubits := strict_int(nq_val, 'n_qubits')!
	max_q := match backend {
		'statevector' { policy.max_statevector_qubits }
		'density_matrix' { policy.max_density_qubits }
		else { policy.max_stabilizer_qubits }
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

	if backend == 'density_matrix' {
		mut dm := sim.simulate_density_matrix(circ, cfg)!
		noise_ch := if nv := obj['noise_channel'] {
			strict_string(nv, 'noise_channel')!.to_lower()
		} else {
			'none'
		}
		noise_p := if pv := obj['noise_prob'] { strict_f64(pv, 'noise_prob')! } else { 0.0 }
		if noise_ch != 'none' && noise_p > 0.0 {
			if noise_p < 0.0 || noise_p > 1.0 {
				return error('vql_simulate_circuit: noise_prob (${noise_p}) must be in [0, 1]')
			}
			channel := match noise_ch {
				'depolarizing' { sim.depolarizing_channel(noise_p)! }
				'bit_flip' { sim.bit_flip_channel(noise_p)! }
				'phase_flip' { sim.phase_flip_channel(noise_p)! }
				'amplitude_damping' { sim.amplitude_damping_channel(noise_p)! }
				else {
					return error('vql_simulate_circuit: unsupported noise_channel `${noise_ch}`')
				}
			}
			for q in 0 .. n_qubits {
				dm.apply_kraus(channel, [q])!
			}
		}
		probs := dm.probabilities()
		mut top_states := []json.Any{}
		for idx, p in probs {
			if p > 1e-9 && top_states.len < 32 {
				top_states << json.Any({
					'basis_index': json.Any(idx)
					'probability': json.Any(p)
				})
			}
		}
		return json.encode({
			'backend':       json.Any('density_matrix')
			'n_qubits':      json.Any(n_qubits)
			'gate_count':    json.Any(circ.ops.len)
			'noise_channel': json.Any(noise_ch)
			'noise_prob':    json.Any(noise_p)
			'trace_re':      json.Any(dm.trace().re)
			'purity':        json.Any(qis.purity(dm))
			'entropy':       json.Any(qis.von_neumann_entropy(dm)!)
			'valid_state':   json.Any(dm.is_valid_state(1e-6))
			'top_states':    json.Any(top_states)
		})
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

// run_vql_qasm3_analyze parses and statically analyzes a bounded OpenQASM 3 program via `vql.core`.
pub fn run_vql_qasm3_analyze(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['qasm'])!
	qasm_val := obj['qasm'] or { return error('vql_qasm3_analyze: missing required field `qasm`') }
	src := strict_string(qasm_val, 'qasm')!
	if src.len == 0 || src.len > 65536 {
		return error('vql_qasm3_analyze: qasm source length (${src.len}) must be in 1..65536')
	}

	limits := core.Qasm3Limits{
		max_nesting_depth:   8
		max_loop_iterations: 256
		max_unrolled_ops:    policy.max_circuit_gates
	}
	prog := core.parse_qasm3_program(src, limits)!
	circ := prog.unroll_static(limits)!

	mut gate_counts := map[string]int{}
	mut all_clifford := true
	for op in circ.ops {
		if op.kind == .gate {
			name := op.gate.name()
			gate_counts[name] = gate_counts[name] + 1
			if !op.gate.is_clifford() {
				all_clifford = false
			}
		}
	}
	mut hist := map[string]json.Any{}
	for k, v in gate_counts {
		hist[k] = json.Any(v)
	}

	return json.encode({
		'num_qubits':     json.Any(circ.num_qubits)
		'num_clbits':     json.Any(circ.num_clbits)
		'op_count':       json.Any(circ.ops.len)
		'is_clifford':    json.Any(all_clifford)
		'gate_histogram': json.Any(hist)
		'canonical_qasm': json.Any(prog.to_qasm3())
	})
}

// run_vql_qec_decode builds a stabilizer code DEM and runs MWPM, Union-Find, or syndrome lookup decoding via `vql.qec`.
pub fn run_vql_qec_decode(arguments string, policy ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['code', 'decoder', 'p_x', 'p_z', 'shots', 'seed'])!

	code_name := if v := obj['code'] {
		strict_string(v, 'code')!.to_lower()
	} else {
		'surface_distance_3'
	}
	decoder_name := if v := obj['decoder'] {
		strict_string(v, 'decoder')!.to_lower()
	} else if code_name == 'steane_7_1_3' {
		'syndrome'
	} else {
		'mwpm'
	}
	if decoder_name !in ['mwpm', 'union_find', 'syndrome'] {
		return error('vql_qec_decode: unsupported decoder `${decoder_name}` (expected mwpm, union_find, or syndrome)')
	}
	p_x := if v := obj['p_x'] { strict_f64(v, 'p_x')! } else { 0.02 }
	p_z := if v := obj['p_z'] { strict_f64(v, 'p_z')! } else { 0.02 }
	if p_x < 0.0 || p_x > 0.5 || p_z < 0.0 || p_z > 0.5 {
		return error('vql_qec_decode: noise rates p_x and p_z must be in [0, 0.5]')
	}
	shots := if v := obj['shots'] { strict_int(v, 'shots')! } else { 200 }
	if shots < 1 || shots > policy.max_qec_shots {
		return error('vql_qec_decode: shots (${shots}) must be in 1..${policy.max_qec_shots}')
	}
	seed := if v := obj['seed'] { u64(strict_int(v, 'seed')!) } else { u64(42) }

	code := match code_name {
		'bit_flip_3' {
			qec.bit_flip_3()!
		}
		'phase_flip_3' {
			qec.phase_flip_3()!
		}
		'surface_distance_3' {
			qec.surface_distance_3()!
		}
		'steane_7_1_3' {
			qec.steane_7_1_3()!
		}
		else {
			return error('vql_qec_decode: unsupported code `${code_name}` (expected bit_flip_3, phase_flip_3, surface_distance_3, or steane_7_1_3)')
		}
	}
	code.validate()!

	if decoder_name == 'syndrome' {
		dec := qec.new_syndrome_decoder(code, 1)!
		mut verified := 0
		for q in 0 .. code.n {
			err_p := qec.pauli_single(code.n, q, .x)!
			_, ok := dec.decode_and_verify(err_p)!
			if ok {
				verified++
			}
		}
		return json.encode({
			'code':               json.Any(code_name)
			'decoder':            json.Any('syndrome')
			'n_physical_qubits':  json.Any(code.n)
			'k_logical_qubits':   json.Any(code.k)
			'distance':           json.Any(code.d)
			'n_stabilizers':      json.Any(code.stabilizers.len)
			'single_x_tested':    json.Any(code.n)
			'single_x_corrected': json.Any(verified)
			'logical_error_rate': json.Any(f64(code.n - verified) / f64(code.n))
		})
	}

	dem := if code_name == 'bit_flip_3' {
		qec.dem_from_x_noise(code, if p_x > 0.0 { p_x } else { 0.02 })!
	} else if code_name == 'phase_flip_3' {
		qec.dem_from_z_noise(code, if p_z > 0.0 { p_z } else { 0.02 })!
	} else {
		qec.dem_from_stabilizer_code(code, p_x, p_z)!
	}

	batch := dem.sample_detectors(shots, seed)!
	logical_err_rate := if decoder_name == 'union_find' {
		dec := qec.new_union_find_decoder(dem)!
		dec.decode_dem_batch(batch)!
	} else {
		dec := qec.new_mwpm_decoder(dem)!
		dec.decode_dem_batch(batch)!
	}

	return json.encode({
		'code':               json.Any(code_name)
		'decoder':            json.Any(decoder_name)
		'n_physical_qubits':  json.Any(code.n)
		'k_logical_qubits':   json.Any(code.k)
		'distance':           json.Any(code.d)
		'n_stabilizers':      json.Any(code.stabilizers.len)
		'p_x':                json.Any(p_x)
		'p_z':                json.Any(p_z)
		'shots':              json.Any(shots)
		'logical_error_rate': json.Any(logical_err_rate)
	})
}

// run_vql_variational_qis evaluates bounded H2 VQE, MaxCut QAOA, or QIS entanglement metrics via `vql.algo` and `vql.qis`.
pub fn run_vql_variational_qis(arguments string, _ ToolPolicy) !string {
	obj := decode_json_object(arguments)!
	reject_unknown_keys(obj, ['mode', 'bond_distance', 'max_iters', 'num_nodes', 'edges', 'gammas',
		'betas', 'n_qubits'])!

	mode := if v := obj['mode'] { strict_string(v, 'mode')!.to_lower() } else { 'vqe_h2' }
	match mode {
		'vqe_h2' {
			bond := if v := obj['bond_distance'] { strict_f64(v, 'bond_distance')! } else { 0.735 }
			if bond < 0.2 || bond > 4.0 {
				return error('vql_variational_qis: bond_distance (${bond}) must be in [0.2, 4.0] Angstrom')
			}
			iters := if v := obj['max_iters'] { strict_int(v, 'max_iters')! } else { 40 }
			if iters < 1 || iters > 100 {
				return error('vql_variational_qis: max_iters (${iters}) must be in 1..100')
			}
			res := algo.vqe_optimize_h2(bond, iters)!
			return json.encode({
				'mode':          json.Any('vqe_h2')
				'bond_distance': json.Any(bond)
				'energy':        json.Any(res.energy)
				'exact_energy':  json.Any(res.exact_energy)
				'iterations':    json.Any(res.iterations)
				'params':        json.Any(res.params.map(json.Any(it)))
			})
		}
		'qaoa_maxcut' {
			n_nodes := if v := obj['num_nodes'] { strict_int(v, 'num_nodes')! } else { 4 }
			if n_nodes < 2 || n_nodes > 8 {
				return error('vql_variational_qis: num_nodes (${n_nodes}) must be in 2..8')
			}
			mut edges := [][2]int{}
			if ev := obj['edges'] {
				arr := strict_array(ev, 'edges')!
				if arr.len == 0 || arr.len > 28 {
					return error('vql_variational_qis: edges count must be in 1..28')
				}
				for idx, item in arr {
					pair := strict_array(item, 'edges[${idx}]')!
					if pair.len != 2 {
						return error('vql_variational_qis: each edge must have 2 node indices')
					}
					edges << [strict_int(pair[0], 'edges[${idx}][0]')!,
						strict_int(pair[1], 'edges[${idx}][1]')!]!
				}
			} else {
				for i in 0 .. n_nodes {
					edges << [i, (i + 1) % n_nodes]!
				}
			}
			gammas := if gv := obj['gammas'] {
				strict_f64_array(gv, 'gammas', 1, 4)!
			} else {
				[0.6]
			}
			betas := if bv := obj['betas'] {
				strict_f64_array(bv, 'betas', 1, 4)!
			} else {
				[0.4]
			}
			circ := algo.qaoa_maxcut_circuit(n_nodes, edges, gammas, betas)!
			sv := sim.simulate_statevector(circ, sim.SimulationConfig{
				use_seed:         true
				seed:             42
				respect_host_mem: true
			})!
			exp_cut := algo.qaoa_maxcut_expectation(sv, edges)!
			return json.encode({
				'mode':               json.Any('qaoa_maxcut')
				'num_nodes':          json.Any(n_nodes)
				'num_edges':          json.Any(edges.len)
				'expected_cut_value': json.Any(exp_cut)
				'gate_count':         json.Any(circ.ops.len)
			})
		}
		'entanglement_ghz' {
			nq := if v := obj['n_qubits'] { strict_int(v, 'n_qubits')! } else { 3 }
			if nq < 2 || nq > 8 {
				return error('vql_variational_qis: n_qubits (${nq}) must be in 2..8')
			}
			circ := algo.ghz_state(nq)!
			cfg := sim.SimulationConfig{
				use_seed:         true
				seed:             42
				respect_host_mem: true
			}
			sv := sim.simulate_statevector(circ, cfg)!
			dm := sim.density_matrix_from_statevector(sv, cfg)!
			ent := qis.entanglement_entropy(sv, [0])!
			fid := qis.statevector_fidelity(sv, sv)!
			return json.encode({
				'mode':                 json.Any('entanglement_ghz')
				'n_qubits':             json.Any(nq)
				'purity':               json.Any(qis.purity(dm))
				'fidelity':             json.Any(fid)
				'entanglement_entropy': json.Any(ent)
			})
		}
		else {
			return error('vql_variational_qis: unsupported mode `${mode}` (expected vqe_h2, qaoa_maxcut, or entanglement_ghz)')
		}
	}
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
