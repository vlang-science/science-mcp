module tools

import context
import json2 as json
import math
import os

fn make_temp_workspace(suffix string) !string {
	dir := os.join_path(os.temp_dir(), 'science_mcp_tools_test_${os.getpid()}_${suffix}')
	os.rmdir_all(dir) or {}
	os.mkdir_all(dir)!
	return dir
}

fn test_vsl_solve_linear_accuracy_and_bounds() {
	policy := default_tool_policy(os.temp_dir())
	raw := run_vsl_solve_linear('{"a":[[2.0,1.0],[1.0,3.0]],"b":[1.0,2.0]}', policy)!
	parsed := json.decode[json.Any](raw)!.as_map()
	x_arr := (parsed['x'] or { json.Any([]json.Any{}) }).as_array()
	assert x_arr.len == 2
	assert math.abs(x_arr[0].f64() - 0.2) < 1e-10
	assert math.abs(x_arr[1].f64() - 0.6) < 1e-10
	res_inf := (parsed['max_residual_inf'] or { json.Any(1.0) }).f64()
	assert res_inf < 1e-12

	// Negative test: matrix dimension exceeding N <= 256 must fail before LAPACK allocation
	mut big_rows := []string{cap: 257}
	mut b_vals := []string{cap: 257}
	for _ in 0 .. 257 {
		big_rows << '[1.0]'
		b_vals << '1.0'
	}
	oversized := '{"a":[${big_rows.join(',')}],"b":[${b_vals.join(',')}]}'
	if _ := run_vsl_solve_linear(oversized, policy) {
		assert false, 'expected N=257 matrix to be rejected'
	}
}

fn test_vsl_ode_rk45_and_bounds() {
	policy := default_tool_policy(os.temp_dir())
	raw := run_vsl_ode_rk45('{"system":"harmonic","y0":[1.0,0.0],"t_start":0.0,"t_end":1.5707963267948966,"params":[1.0]}',
		policy)!
	parsed := json.decode[json.Any](raw)!.as_map()
	st := (parsed['state'] or { json.Any([]json.Any{}) }).as_array()
	assert st.len == 2
	assert math.abs(st[0].f64()) < 1e-4
	assert math.abs(st[1].f64() + 1.0) < 1e-4

	if _ := run_vsl_ode_rk45('{"system":"harmonic","y0":[1.0,0.0],"t_end":1.0,"max_steps":5001}',
		policy)
	{
		assert false, 'expected max_steps > 5000 to be rejected'
	}
}

fn test_vdl_query_summary_and_path_traversal_rejection() {
	ws := make_temp_workspace('vdl')!
	outside := make_temp_workspace('outside')!
	defer {
		os.rmdir_all(ws) or {}
		os.rmdir_all(outside) or {}
	}
	csv_path := os.join_path(ws, 'sample.csv')
	os.write_file(csv_path, 'id,val\n1,10.0\n2,20.0\n3,30.0\n')!
	secret_path := os.join_path(outside, 'secret.csv')
	os.write_file(secret_path, 'secret,token\n1,abc\n')!
	symlink_path := os.join_path(ws, 'escape.csv')
	os.symlink(secret_path, symlink_path)!

	policy := default_tool_policy(ws)
	raw := run_vdl_query_summary('{"path":"sample.csv"}', policy)!
	parsed := json.decode[json.Any](raw)!.as_map()
	assert (parsed['rows'] or { json.Any(0) }).int() == 3
	assert (parsed['cols'] or { json.Any(0) }).int() == 2

	// Negative security tests: path traversal, absolute paths, URL-encoded traversal, and symlink escape
	for bad_path in ['../outside/secret.csv', '../../etc/passwd', '/etc/passwd', '%2e%2e/secret.csv',
		'escape.csv'] {
		if _ := run_vdl_query_summary('{"path":"${bad_path}"}', policy) {
			assert false, 'expected path traversal `${bad_path}` to be rejected'
		}
	}
	if _ := validate_workspace_path('/', 'etc/passwd') {
		assert false, 'expected filesystem root `/` workspace_root to be rejected'
	} else {
		assert err.msg().contains('filesystem root')
	}
	if _ := run_vdl_query_summary('{"path":"etc/passwd","format":"csv"}', default_tool_policy('/')) {
		assert false, 'expected run_vdl_query_summary with `/` workspace_root to be rejected'
	} else {
		assert err.msg().contains('filesystem root')
	}
}

fn test_vql_simulate_circuit_bounds_and_clifford_gate_check() {
	policy := default_tool_policy(os.temp_dir())
	raw := run_vql_simulate_circuit('{"backend":"statevector","n_qubits":2,"preset":"bell","shots":100,"seed":7}',
		policy)!
	parsed := json.decode[json.Any](raw)!.as_map()
	assert (parsed['n_qubits'] or { json.Any(0) }).int() == 2
	assert (parsed['nonzero_count'] or { json.Any(0) }).int() == 2

	// Clifford backend supports up to 100 qubits
	stab_raw := run_vql_simulate_circuit('{"backend":"stabilizer","n_qubits":20,"preset":"ghz"}',
		policy)!
	stab_parsed := json.decode[json.Any](stab_raw)!.as_map()
	assert (stab_parsed['generator_count'] or { json.Any(0) }).int() == 20

	// Negative tests: oversized qubit counts and non-Clifford gate on stabilizer
	if _ := run_vql_simulate_circuit('{"backend":"statevector","n_qubits":15,"preset":"bell"}',
		policy)
	{
		assert false, 'expected statevector n_qubits=15 to be rejected'
	}
	if _ := run_vql_simulate_circuit('{"backend":"stabilizer","n_qubits":101,"preset":"ghz"}',
		policy)
	{
		assert false, 'expected stabilizer n_qubits=101 to be rejected'
	}
	if _ := run_vql_simulate_circuit('{"backend":"stabilizer","n_qubits":2,"gates":[{"op":"t","targets":[0]}]}',
		policy)
	{
		assert false, 'expected non-Clifford T gate on stabilizer to be rejected'
	}
}

fn test_vsciml_vsim_ecosystem_and_zero_arbitrary_exec_contract() {
	policy := default_tool_policy(os.temp_dir())

	pinn_raw := run_vsciml_pinn_1d('{"rhs_mode":"sin_pi","epochs":25,"n_collocation":12,"hidden_dim":8}',
		policy)!
	pinn_parsed := json.decode[json.Any](pinn_raw)!.as_map()
	assert (pinn_parsed['epochs_run'] or { json.Any(0) }).int() == 25

	if _ := run_vsciml_pinn_1d('{"epochs":501}', policy) {
		assert false, 'expected epochs=501 to be rejected'
	}

	sim_raw := run_vsim_step_sim('{"steps":20,"dt":0.02,"init_theta":0.05}', policy)!
	sim_parsed := json.decode[json.Any](sim_raw)!.as_map()
	assert (sim_parsed['deployment_mode'] or { json.Any('') }).str() == 'simulation_only'
	assert (sim_parsed['hardware_actuation'] or { json.Any(true) }).bool() == false

	if _ := run_vsim_step_sim('{"steps":2001}', policy) {
		assert false, 'expected steps=2001 to be rejected'
	}

	eco_raw := run_ecosystem_version_check('{}', policy)!
	assert eco_raw.contains('hardware-unverified')
	assert eco_raw.contains('draft-unaudited')

	descriptors := default_tool_descriptors(policy)
	assert descriptors.len == 7
	for d in descriptors {
		assert !is_forbidden_exec_tool(d.tool.name)
	}
	assert is_forbidden_exec_tool('run_shell')
	assert is_forbidden_exec_tool('eval_v_code')

	lc_tools := to_langchain_tools(policy)!
	assert lc_tools.len == 7
	mut ctx := context.background()
	lc_res := lc_tools[0].call(mut ctx, '{"a":[[1.0,0.0],[0.0,2.0]],"b":[3.0,4.0]}')!
	assert lc_res.contains('dimension')
}
