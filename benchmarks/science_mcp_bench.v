module main

import mcp
import os
import science_mcp.server
import time

fn main() {
	smoke := '--smoke' in os.args
	iters_rpc := if smoke { 25 } else { 500 }
	iters_tool := if smoke { 10 } else { 200 }

	mut srv := server.new_science_mcp_server(workspace_root: os.getwd()) or { panic(err) }
	mut client := srv.connect_in_process('bench-client', '0.1.0')
	defer {
		client.close()
	}
	client.initialize() or { panic(err) }

	// Warm-up outside timing loops
	for _ in 0 .. 5 {
		_ = client.request_message('tools/list', mcp.empty_object) or { panic(err) }
		_ = client.send_request(mcp.Request{
			id:     '99'
			method: 'tools/call'
			params: '{"name":"vsl_solve_linear","arguments":{"a":[[2.0,1.0],[1.0,3.0]],"b":[1.0,2.0]}}'
		}) or { panic(err) }
	}

	// 1. JSON-RPC tools/list dispatch throughput
	sw_list := time.new_stopwatch()
	for _ in 0 .. iters_rpc {
		resp := client.request_message('tools/list', mcp.empty_object) or { panic(err) }
		if resp.error.code != 0 {
			panic('tools/list failed: ${resp.error.message}')
		}
	}
	list_ns := sw_list.elapsed().nanoseconds()
	list_us := f64(list_ns) / (1e3 * f64(iters_rpc))

	// 2. Bounded 8x8 linear solve tool call
	mut rows := []string{len: 8}
	mut rhs := []string{len: 8}
	for i in 0 .. 8 {
		mut cols := []string{len: 8}
		for j in 0 .. 8 {
			cols[j] = if i == j { '4.0' } else { '0.1' }
		}
		rows[i] = '[${cols.join(',')}]'
		rhs[i] = '1.0'
	}
	lin_params := '{"name":"vsl_solve_linear","arguments":{"a":[${rows.join(',')}],"b":[${rhs.join(',')}]}}'
	sw_lin := time.new_stopwatch()
	for i in 0 .. iters_tool {
		resp := client.send_request(mcp.Request{
			id:     '${1000 + i}'
			method: 'tools/call'
			params: lin_params
		}) or { panic(err) }
		if resp.error.code != 0 {
			panic('vsl_solve_linear failed: ${resp.error.message}')
		}
	}
	lin_us := f64(sw_lin.elapsed().nanoseconds()) / (1e3 * f64(iters_tool))

	// 3. Bounded 4-qubit statevector & 16-qubit stabilizer simulation via MCP
	q_sv_params := '{"name":"vql_simulate_circuit","arguments":{"backend":"statevector","n_qubits":4,"preset":"ghz"}}'
	sw_sv := time.new_stopwatch()
	for i in 0 .. iters_tool {
		resp := client.send_request(mcp.Request{
			id:     '${2000 + i}'
			method: 'tools/call'
			params: q_sv_params
		}) or { panic(err) }
		if resp.error.code != 0 {
			panic('vql_simulate_circuit sv failed: ${resp.error.message}')
		}
	}
	sv_us := f64(sw_sv.elapsed().nanoseconds()) / (1e3 * f64(iters_tool))

	q_stab_params := '{"name":"vql_simulate_circuit","arguments":{"backend":"stabilizer","n_qubits":16,"preset":"ghz"}}'
	sw_stab := time.new_stopwatch()
	for i in 0 .. iters_tool {
		resp := client.send_request(mcp.Request{
			id:     '${3000 + i}'
			method: 'tools/call'
			params: q_stab_params
		}) or { panic(err) }
		if resp.error.code != 0 {
			panic('vql_simulate_circuit stab failed: ${resp.error.message}')
		}
	}
	stab_us := f64(sw_stab.elapsed().nanoseconds()) / (1e3 * f64(iters_tool))

	// 4. Read-only resource & skills/list dispatch
	sw_res := time.new_stopwatch()
	for _ in 0 .. iters_rpc {
		_ = client.request_message('resources/read', {
			'uri': 'vlang-science://backends/maturity'
		}) or { panic(err) }
	}
	res_us := f64(sw_res.elapsed().nanoseconds()) / (1e3 * f64(iters_rpc))

	println('science_mcp_tools_list_us=${list_us:.3f}')
	println('science_mcp_vsl_solve_8x8_us=${lin_us:.3f}')
	println('science_mcp_vql_statevector_4q_us=${sv_us:.3f}')
	println('science_mcp_vql_stabilizer_16q_us=${stab_us:.3f}')
	println('science_mcp_resources_read_us=${res_us:.3f}')
}
