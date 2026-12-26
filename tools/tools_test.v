module tools

import context
import encoding.binary
import json2 as json
import math
import os

fn make_temp_workspace(suffix string) !string {
	dir := os.join_path(os.temp_dir(), 'science_mcp_tools_test_${os.getpid()}_${suffix}')
	os.rmdir_all(dir) or {}
	os.mkdir_all(dir)!
	return dir
}

fn build_synthetic_gguf_v3() []u8 {
	mut out := []u8{}
	mut b4 := []u8{len: 4}
	mut b8 := []u8{len: 8}
	// Magic "GGUF" = 0x46554747
	binary.little_endian_put_u32(mut b4, u32(0x46554747))
	out << b4
	// Version 3
	binary.little_endian_put_u32(mut b4, u32(3))
	out << b4
	// Tensor count = 1
	binary.little_endian_put_u64(mut b8, u64(1))
	out << b8
	// Metadata KV count = 1
	binary.little_endian_put_u64(mut b8, u64(1))
	out << b8
	// KV[0]: "general.architecture" -> STRING "llama"
	key := 'general.architecture'
	binary.little_endian_put_u64(mut b8, u64(key.len))
	out << b8
	out << key.bytes()
	binary.little_endian_put_u32(mut b4, u32(8)) // STRING
	out << b4
	val := 'llama'
	binary.little_endian_put_u64(mut b8, u64(val.len))
	out << b8
	out << val.bytes()
	// Tensor[0]: "blk.0.attn_q.weight", rank=2, dims=[64, 64], type=Q4_K (12), offset=0
	tname := 'blk.0.attn_q.weight'
	binary.little_endian_put_u64(mut b8, u64(tname.len))
	out << b8
	out << tname.bytes()
	binary.little_endian_put_u32(mut b4, u32(2))
	out << b4
	binary.little_endian_put_u64(mut b8, u64(64))
	out << b8
	binary.little_endian_put_u64(mut b8, u64(64))
	out << b8
	binary.little_endian_put_u32(mut b4, u32(12)) // Q4_K
	out << b4
	binary.little_endian_put_u64(mut b8, u64(0))
	out << b8
	return out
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

fn test_vsl_ode_fft_stats_roots_and_ml_tools() {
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

	// FFT spectrum with Parseval energy conservation
	fft_raw := run_vsl_fft_spectrum('{"signal":[1.0,0.0,-1.0,0.0,1.0,0.0,-1.0,0.0],"sample_rate":8.0}',
		policy)!
	fft_map := json.decode[json.Any](fft_raw)!.as_map()
	assert (fft_map['dominant_bin'] or { json.Any(0) }).int() == 2
	assert (fft_map['parseval_abs_error'] or { json.Any(1.0) }).f64() < 1e-9

	// Stats + bivariate linear fit
	stats_raw := run_vsl_stats_inference('{"x":[1.0,2.0,3.0,4.0,5.0],"y":[2.0,4.0,6.0,8.0,10.0],"mu0":3.0}',
		policy)!
	stats_map := json.decode[json.Any](stats_raw)!.as_map()
	assert math.abs((stats_map['mean'] or { json.Any(0.0) }).f64() - 3.0) < 1e-12
	assert stats_raw.contains('"pearson_r"')

	// Root finding (sqrt(2)) + Simpson quadrature (integral of x^2 on [0, 2] = 8/3)
	root_raw := run_vsl_roots_integrate('{"operation":"root_bisection","family":"polynomial","coeffs":[-2.0,0.0,1.0],"a":1.0,"b":2.0}',
		policy)!
	root_map := json.decode[json.Any](root_raw)!.as_map()
	assert math.abs((root_map['root'] or { json.Any(0.0) }).f64() - math.sqrt2) < 1e-5

	int_raw := run_vsl_roots_integrate('{"operation":"integrate_simpson","family":"polynomial","coeffs":[0.0,0.0,1.0],"a":0.0,"b":2.0,"n_subintervals":100}',
		policy)!
	int_map := json.decode[json.Any](int_raw)!.as_map()
	assert math.abs((int_map['integral'] or { json.Any(0.0) }).f64() - (8.0 / 3.0)) < 1e-5

	// Classical ML: PCA and K-Means
	pca_raw := run_vsl_ml_analyze('{"algorithm":"pca","data":[[1.0,2.0],[2.0,4.1],[3.0,5.9],[4.0,8.1]],"n_components":1}',
		policy)!
	assert pca_raw.contains('"explained_variance_ratio"')

	km_raw := run_vsl_ml_analyze('{"algorithm":"kmeans","data":[[0.0,0.0],[0.2,0.1],[10.0,10.0],[10.2,9.9]],"k":2,"seed":7}',
		policy)!
	assert km_raw.contains('"inertia"')
}

fn test_vtl_tools() {
	policy := default_tool_policy(os.temp_dir())

	svd_raw := run_vtl_tensor_stats('{"operation":"svd","matrix":[[3.0,0.0],[0.0,4.0]]}', policy)!
	svd_map := json.decode[json.Any](svd_raw)!.as_map()
	svals := (svd_map['singular_values'] or { json.Any([]json.Any{}) }).as_array()
	assert svals.len == 2
	assert math.abs(svals[0].f64() - 4.0) < 1e-6

	mm_raw := run_vtl_tensor_stats('{"operation":"matmul","matrix":[[1.0,2.0],[3.0,4.0]],"rhs":[[2.0,0.0],[0.0,2.0]]}',
		policy)!
	assert mm_raw.contains('"operation":"matmul"')

	ag_raw := run_vtl_autograd_check('{"expression":"quadratic","values":[1.5,-2.0,3.0]}', policy)!
	ag_map := json.decode[json.Any](ag_raw)!.as_map()
	assert (ag_map['passed'] or { json.Any(false) }).bool() == true

	la_raw := run_vtl_layer_analyzer('{"batch_size":4,"dtype":"f16","layers":[{"type":"linear","in_features":128,"out_features":64},{"type":"conv2d","in_channels":3,"out_channels":16,"kernel_size":3,"height":16,"width":16},{"type":"attention","d_model":64,"seq_len":32}]}',
		policy)!
	assert la_raw.contains('"total_params"')
	assert la_raw.contains('"total_flops"')
}

fn test_vdl_tools_and_path_traversal_rejection() {
	ws := make_temp_workspace('vdl')!
	outside := make_temp_workspace('outside')!
	defer {
		os.rmdir_all(ws) or {}
		os.rmdir_all(outside) or {}
	}
	csv_path := os.join_path(ws, 'sample.csv')
	os.write_file(csv_path, 'group,val\na,10.0\na,20.0\nb,30.0\nb,40.0\n')!
	secret_path := os.join_path(outside, 'secret.csv')
	os.write_file(secret_path, 'secret,token\n1,abc\n')!
	symlink_path := os.join_path(ws, 'escape.csv')
	os.symlink(secret_path, symlink_path)!

	policy := default_tool_policy(ws)
	raw := run_vdl_query_summary('{"path":"sample.csv"}', policy)!
	parsed := json.decode[json.Any](raw)!.as_map()
	assert (parsed['rows'] or { json.Any(0) }).int() == 4
	assert (parsed['cols'] or { json.Any(0) }).int() == 2

	agg_raw := run_vdl_filter_aggregate('{"path":"sample.csv","filter_column":"val","filter_op":"ge","filter_value":20.0,"group_by":["group"],"agg_column":"val","agg_op":"mean"}',
		policy)!
	assert agg_raw.contains('"plan"')
	assert agg_raw.contains('"rows_preview"')

	sk_raw := run_vdl_profile_sketches('{"path":"sample.csv","column":"group","top_k":5}', policy)!
	sk_map := json.decode[json.Any](sk_raw)!.as_map()
	assert (sk_map['approx_nunique'] or { json.Any(0.0) }).f64() >= 1.5
	assert sk_raw.contains('"top_k"')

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
}

fn test_vql_vpqc_llama_langchain_tools() {
	ws := make_temp_workspace('multi')!
	defer {
		os.rmdir_all(ws) or {}
	}
	os.write_file_array(os.join_path(ws, 'tiny.gguf'), build_synthetic_gguf_v3())!
	os.write_file(os.join_path(ws, 'crypto_sample.v'), 'import crypto.rsa\n// legacy rsa-2048\n')!
	policy := default_tool_policy(ws)

	// VQL: statevector, noisy density matrix, stabilizer, QASM 3, QEC, VQE/QAOA/QIS
	raw := run_vql_simulate_circuit('{"backend":"statevector","n_qubits":2,"preset":"bell","shots":100,"seed":7}',
		policy)!
	parsed := json.decode[json.Any](raw)!.as_map()
	assert (parsed['nonzero_count'] or { json.Any(0) }).int() == 2

	dm_raw := run_vql_simulate_circuit('{"backend":"density_matrix","n_qubits":2,"preset":"bell","noise_channel":"depolarizing","noise_prob":0.1}',
		policy)!
	dm_map := json.decode[json.Any](dm_raw)!.as_map()
	assert (dm_map['valid_state'] or { json.Any(false) }).bool() == true
	assert (dm_map['purity'] or { json.Any(1.0) }).f64() < 1.0

	stab_raw := run_vql_simulate_circuit('{"backend":"stabilizer","n_qubits":20,"preset":"ghz"}',
		policy)!
	assert stab_raw.contains('"generator_count":20')

	if _ := run_vql_simulate_circuit('{"backend":"statevector","n_qubits":15,"preset":"bell"}',
		policy)
	{
		assert false, 'expected statevector n_qubits=15 to be rejected'
	}
	if _ := run_vql_simulate_circuit('{"backend":"stabilizer","n_qubits":2,"gates":[{"op":"t","targets":[0]}]}',
		policy)
	{
		assert false, 'expected non-Clifford T gate on stabilizer to be rejected'
	}

	qasm_raw := run_vql_qasm3_analyze('{"qasm":"OPENQASM 3.0; qubit[2] q; h q[0]; cx q[0], q[1];"}',
		policy)!
	qasm_map := json.decode[json.Any](qasm_raw)!.as_map()
	assert (qasm_map['is_clifford'] or { json.Any(false) }).bool() == true

	qec_raw := run_vql_qec_decode('{"code":"surface_distance_3","decoder":"mwpm","p_x":0.01,"p_z":0.01,"shots":50,"seed":7}',
		policy)!
	assert qec_raw.contains('"logical_error_rate"')
	steane_raw := run_vql_qec_decode('{"code":"steane_7_1_3","decoder":"syndrome"}', policy)!
	assert steane_raw.contains('"single_x_corrected":7')

	vqe_raw := run_vql_variational_qis('{"mode":"vqe_h2","bond_distance":0.735,"max_iters":20}',
		policy)!
	assert vqe_raw.contains('"energy"')

	qaoa_raw := run_vql_variational_qis('{"mode":"qaoa_maxcut","num_nodes":3}', policy)!
	assert qaoa_raw.contains('"expected_cut_value"')

	// VPQC: zero-secret self-test + migration auditor
	for scheme in ['ml-kem-768', 'ml-dsa-65', 'slh-dsa-sha2-128f', 'x25519-mlkem768'] {
		pqc_raw := run_vpqc_params_selftest('{"scheme":"${scheme}","run_selftest":true}', policy)!
		pqc_map := json.decode[json.Any](pqc_raw)!.as_map()
		assert (pqc_map['private_key_exported'] or { json.Any(true) }).bool() == false
		assert pqc_raw.contains('[REDACTED]')
	}

	mig_raw := run_vpqc_audit_migration('{"mode":"algorithm","algorithm":"RSA-2048"}', policy)!
	assert mig_raw.contains('"classification"')
	dir_raw := run_vpqc_audit_migration('{"mode":"directory","path":"."}', policy)!
	assert dir_raw.contains('crypto_sample.v') || dir_raw.contains('"findings"')

	// llama.v / GGUF
	gguf_raw := run_llama_inspect_gguf('{"path":"tiny.gguf"}', policy)!
	gguf_map := json.decode[json.Any](gguf_raw)!.as_map()
	assert (gguf_map['architecture'] or { json.Any('') }).str() == 'llama'
	assert (gguf_map['tensor_count'] or { json.Any(0) }).int() == 1

	mem_raw := run_llama_memory_budget('{"params_billions":8.0,"quant":"q4_k_m","context_length":8192}',
		policy)!
	assert mem_raw.contains('"total_gib"')

	// LangChainV: redacted prompt, LSH dedup, eval + redacted OTLP trace
	prompt_raw := run_langchainv_render_prompt('{"template":"Hello {user}, key={api_key}","values":{"user":"Ada","api_key":"super-secret-value"}}',
		policy)!
	assert prompt_raw.contains('Ada')
	assert prompt_raw.contains('[REDACTED]')
	assert !prompt_raw.contains('super-secret-value')

	dedup_raw := run_langchainv_dedup_similarity('{"documents":["vlang science quantum circuits","vlang science quantum circuits simulator","classical linear algebra solver"],"threshold":0.5}',
		policy)!
	assert dedup_raw.contains('"pairs"')

	eval_raw := run_langchainv_eval_trace('{"actual_output":"ok","expected_output":"ok","actual_tools":["vsl_solve_linear"],"expected_tools":["vsl_solve_linear"],"latency_ms":25,"max_latency_ms":100,"span_attributes":{"api_token":"leaked-nope","domain":"vsl"}}',
		policy)!
	assert eval_raw.contains('"all_passed":true')
	assert !eval_raw.contains('leaked-nope')
}

fn test_vsciml_vsim_studio_ecosystem_and_zero_arbitrary_exec_contract() {
	policy := default_tool_policy(os.temp_dir())

	pinn_raw := run_vsciml_pinn_1d('{"rhs_mode":"sin_pi","epochs":20,"n_collocation":10,"hidden_dim":8}',
		policy)!
	pinn_parsed := json.decode[json.Any](pinn_raw)!.as_map()
	assert (pinn_parsed['epochs_run'] or { json.Any(0) }).int() == 20

	heat_raw := run_vsciml_heat_neural_ode('{"mode":"heat_pinn","epochs":15,"n_collocation":8,"hidden_dim":6}',
		policy)!
	assert heat_raw.contains('"mode":"heat_pinn"')

	node_raw := run_vsciml_heat_neural_ode('{"mode":"neural_ode","y0":[1.0,0.0],"t_end":0.5}',
		policy)!
	assert node_raw.contains('"grad_theta_norm"')

	uq_raw := run_vsciml_sindy_uq('{"mode":"laplace_uq","xs":[0.0,0.25,0.5,0.75,1.0],"ys":[0.0,0.24,0.51,0.74,1.01]}',
		policy)!
	assert uq_raw.contains('"pred_std"')

	sindy_raw := run_vsciml_sindy_uq('{"mode":"sindy","times":[0.0,0.1,0.2,0.3,0.4,0.5],"states":[[1.0],[0.9048],[0.8187],[0.7408],[0.6703],[0.6065]]}',
		policy)!
	assert sindy_raw.contains('"equations"')

	// VSim: simulation_only unconditionally
	sim_raw := run_vsim_step_sim('{"steps":20,"dt":0.02,"init_theta":0.05}', policy)!
	sim_parsed := json.decode[json.Any](sim_raw)!.as_map()
	assert (sim_parsed['deployment_mode'] or { json.Any('') }).str() == 'simulation_only'
	assert (sim_parsed['hardware_actuation'] or { json.Any(true) }).bool() == false

	for mode in ['double_pendulum', 'planar_arm', 'mpc_cartpole', 'rl_reinforce'] {
		r_raw := run_vsim_robotics_rl('{"mode":"${mode}","steps":15,"episodes":20}', policy)!
		r_map := json.decode[json.Any](r_raw)!.as_map()
		assert (r_map['simulation_only'] or { json.Any(false) }).bool() == true
		assert (r_map['hardware_actuation'] or { json.Any(true) }).bool() == false
	}

	// Studio bridge: notebook validator, pipeline DAG compiler, 10-domain catalog
	nb_raw := run_studio_notebook_inspect('{"notebook_json":"{\\"cells\\":[{\\"id\\":\\"a\\",\\"kernel\\":\\"vsl.stats_summary\\"},{\\"id\\":\\"b\\",\\"kernel\\":\\"viz.line_plot\\",\\"depends_on\\":[\\"a\\"]}]}"}',
		policy)!
	assert nb_raw.contains('"valid":true')

	// Cycle rejection in notebook DAG
	if _ := run_studio_notebook_inspect('{"notebook_json":"{\\"cells\\":[{\\"id\\":\\"a\\",\\"depends_on\\":[\\"b\\"]},{\\"id\\":\\"b\\",\\"depends_on\\":[\\"a\\"]}]}"}',
		policy)
	{
		assert false, 'expected cyclic notebook DAG to be rejected'
	}

	pipe_raw := run_studio_pipeline_validate('{"name":"spectral-lab","nodes":[{"id":"n1","tool":"vsl_ode_rk45"},{"id":"n2","tool":"vsl_fft_spectrum"}],"edges":[{"from":"n1","to":"n2"}]}',
		policy)!
	assert pipe_raw.contains('"sandbox_safe":true')

	cat_raw := run_studio_template_catalog('{}', policy)!
	cat_map := json.decode[json.Any](cat_raw)!.as_map()
	assert (cat_map['template_count'] or { json.Any(0) }).int() == 10

	eco_raw := run_ecosystem_version_check('{}', policy)!
	assert eco_raw.contains('hardware-unverified')
	assert eco_raw.contains('draft-unaudited')

	descriptors := default_tool_descriptors(policy)
	assert descriptors.len == 32
	for d in descriptors {
		assert !is_forbidden_exec_tool(d.tool.name)
		uri := d.tool.ui_resource_uri() or { panic('expected ui:// metadata on ${d.tool.name}') }
		assert uri.starts_with('ui://vlang-science/')
	}
	assert is_forbidden_exec_tool('run_shell')
	assert is_forbidden_exec_tool('eval_v_code')

	lc_tools := to_langchain_tools(policy)!
	assert lc_tools.len == 32
	mut ctx := context.background()
	lc_res := lc_tools[0].call(mut ctx, '{"a":[[1.0,0.0],[0.0,2.0]],"b":[3.0,4.0]}')!
	assert lc_res.contains('dimension')
}
