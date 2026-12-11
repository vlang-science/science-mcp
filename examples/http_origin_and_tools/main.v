module main

import mcp
import net.http
import science_mcp.server

fn main() {
	mut srv := server.new_science_mcp_server() or { panic(err) }

	// Verify Origin DNS-rebinding protection via handle_http_request
	mut bad_hdr := http.new_header_from_map({
		http.CommonHeader.content_type: 'application/json'
		http.CommonHeader.accept:       'application/json'
	})
	bad_hdr.set_custom('Origin', 'https://untrusted.example') or { panic(err) }
	blocked := srv.handle_http_request(http.Request{
		method: .post
		url:    '/mcp'
		header: bad_hdr
		data:   '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"demo","version":"1"}}}'
	})
	println('Untrusted Origin HTTP status: ${blocked.status_code}')

	mut client := srv.connect_in_process('http-demo-client', '0.1.0')
	defer {
		client.close()
	}
	client.initialize() or { panic(err) }

	q_res := client.send_request(mcp.Request{
		id:     '10'
		method: 'tools/call'
		params: '{"name":"vql_simulate_circuit","arguments":{"backend":"statevector","n_qubits":2,"preset":"bell","shots":64}}'
	}) or { panic(err) }
	println('vql_simulate_circuit -> ${q_res.result}')

	pinn_res := client.send_request(mcp.Request{
		id:     '11'
		method: 'tools/call'
		params: '{"name":"vsciml_pinn_1d","arguments":{"rhs_mode":"sin_pi","epochs":20,"n_collocation":12,"hidden_dim":8}}'
	}) or { panic(err) }
	println('vsciml_pinn_1d -> ${pinn_res.result}')

	sim_res := client.send_request(mcp.Request{
		id:     '12'
		method: 'tools/call'
		params: '{"name":"vsim_step_sim","arguments":{"steps":25,"dt":0.02,"init_theta":0.05}}'
	}) or { panic(err) }
	println('vsim_step_sim -> ${sim_res.result}')
}
