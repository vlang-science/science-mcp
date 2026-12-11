module main

import mcp
import os
import science_mcp.server

fn main() {
	mut srv := server.new_science_mcp_server(workspace_root: os.getwd()) or { panic(err) }
	if '--serve-stdio' in os.args {
		srv.serve_stdio() or { panic(err) }
		return
	}

	mut client := srv.connect_in_process('stdio-demo-client', '0.1.0')
	defer {
		client.close()
	}
	init := client.initialize() or { panic(err) }
	println('Connected to ${init.server_info.name} v${init.server_info.version} (${init.protocol_version})')

	lin := client.send_request(mcp.Request{
		id:     '1'
		method: 'tools/call'
		params: '{"name":"vsl_solve_linear","arguments":{"a":[[3.0,1.0],[1.0,2.0]],"b":[9.0,8.0]}}'
	}) or { panic(err) }
	println('vsl_solve_linear -> ${lin.result}')

	ode_res := client.send_request(mcp.Request{
		id:     '2'
		method: 'tools/call'
		params: '{"name":"vsl_ode_rk45","arguments":{"system":"harmonic","y0":[1.0,0.0],"t_end":1.0,"params":[1.0]}}'
	}) or { panic(err) }
	println('vsl_ode_rk45 -> ${ode_res.result}')

	eco := client.send_request(mcp.Request{
		id:     '3'
		method: 'tools/call'
		params: '{"name":"ecosystem_version_check","arguments":{}}'
	}) or { panic(err) }
	println('ecosystem_version_check bytes=${eco.result.len}')
}
