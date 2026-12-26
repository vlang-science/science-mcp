module server

import json2 as json
import mcp
import net.http
import os
import ratelimit
import science_mcp.tools
import time

struct ToolsListEnvelope {
	tools []mcp.Tool
}

struct ReadResourceEnvelope {
	contents []mcp.ResourceContents
}

struct ToolTextItem {
	text string
}

fn test_in_process_2025_and_2026_round_trips_and_security_contract() {
	ws := os.join_path(os.temp_dir(), 'science_mcp_srv_test_${os.getpid()}')
	os.rmdir_all(ws) or {}
	os.mkdir_all(ws)!
	defer {
		os.rmdir_all(ws) or {}
	}
	os.write_file(os.join_path(ws, 'metrics.csv'), 'step,loss\n1,0.5\n2,0.25\n')!

	mut srv := new_science_mcp_server(workspace_root: ws)!

	// 1. Stateful 2025-11-25 protocol round-trip
	mut client := srv.connect_in_process('test-client', '0.2.0')
	defer {
		client.close()
	}
	init_res := client.initialize()!
	assert init_res.server_info.name == 'science-mcp'
	assert init_res.server_info.version == '0.2.0'
	assert init_res.protocol_version == mcp.protocol_version_2025_11_25

	list_resp := client.request_message('tools/list', mcp.empty_object)!
	assert list_resp.error.code == 0
	tools_list := json.decode[ToolsListEnvelope](list_resp.result)!
	assert tools_list.tools.len == 32

	// Hard safety assertion: ZERO arbitrary execution tools in tools/list
	for t in tools_list.tools {
		assert !tools.is_forbidden_exec_tool(t.name)
		assert t.name !in ['run_shell', 'eval_v_code', 'os_execute', 'bash']
	}

	// Valid bounded tool call: vsl_solve_linear
	call_resp := client.send_request(mcp.Request{
		id:     '10'
		method: 'tools/call'
		params: '{"name":"vsl_solve_linear","arguments":{"a":[[2.0,0.0],[0.0,4.0]],"b":[6.0,8.0]}}'
	})!
	assert call_resp.error.code == 0
	assert !call_resp.result.contains('"isError":true')
	assert call_resp.result.contains('3')
	assert call_resp.result.contains('2')

	// Negative security test through MCP wire: path traversal rejected
	trav_resp := client.send_request(mcp.Request{
		id:     '11'
		method: 'tools/call'
		params: '{"name":"vdl_query_summary","arguments":{"path":"../../etc/passwd"}}'
	})!
	assert trav_resp.error.code != 0 || trav_resp.result.contains('"isError":true')

	// Negative security test through MCP wire: oversized qubits rejected
	q_resp := client.send_request(mcp.Request{
		id:     '12'
		method: 'tools/call'
		params: '{"name":"vql_simulate_circuit","arguments":{"backend":"statevector","n_qubits":15,"preset":"bell"}}'
	})!
	assert q_resp.error.code != 0 || q_resp.result.contains('"isError":true')

	// Read-only resources, MCP Apps ui://, completions, & skills over MCP
	res_resp := client.request_message('resources/read', {
		'uri': 'vlang-science://backends/maturity'
	})!
	assert res_resp.error.code == 0
	res_env := json.decode[ReadResourceEnvelope](res_resp.result)!
	assert res_env.contents.len == 1
	assert res_env.contents[0].text.contains('hardware-unverified')

	ui_resp := client.request_message('resources/read', {
		'uri': 'ui://vlang-science/workbench'
	})!
	assert ui_resp.error.code == 0
	ui_env := json.decode[ReadResourceEnvelope](ui_resp.result)!
	assert ui_env.contents.len == 1
	assert ui_env.contents[0].mime_type == mcp.ui_resource_mime_type
	assert ui_env.contents[0].text.contains('<!DOCTYPE html>')

	comp_resp := client.send_request(mcp.Request{
		id:     '15'
		method: 'completion/complete'
		params: '{"ref":{"type":"ref/prompt","name":"science-workflow-plan"},"argument":{"name":"domain","value":"vp"}}'
	})!
	assert comp_resp.error.code == 0
	assert comp_resp.result.contains('vpqc')

	skills_res := client.list_skills()!
	assert skills_res.skills.len == 8
	assert srv.list_ui_views().len == 10

	// 2. Stateless 2026-07-28 protocol round-trip
	mut client26 := srv.connect_in_process_2026('test-client-2026', '0.2.0')
	defer {
		client26.close()
	}
	init26 := client26.initialize()!
	assert init26.protocol_version == mcp.protocol_version_2026_07_28
	call26 := client26.send_request(mcp.Request{
		id:     '20'
		method: 'tools/call'
		params: '{"name":"vdl_query_summary","arguments":{"path":"metrics.csv"}}'
	})!
	assert call26.error.code == 0
	tool_res26 := call26.decode_result[mcp.ToolResult]()!
	assert !tool_res26.is_error, 'unexpected tool error: ${tool_res26.content}'
	items26 := json.decode[[]ToolTextItem](tool_res26.content)!
	assert items26.len == 1
	assert items26[0].text.contains('"rows":2')

	skills26 := client26.list_skills()!
	assert skills26.skills.len == 8
	got_skill26 := client26.get_skill(skills26.skills[0].uri)!
	assert got_skill26.skill.uri == skills26.skills[0].uri
}

fn test_http_origin_validation_rejects_untrusted_origin() {
	mut srv := new_science_mcp_server()!

	// Disallowed cross-origin request must be rejected with HTTP 403
	mut bad_header := http.new_header_from_map({
		http.CommonHeader.content_type: 'application/json'
		http.CommonHeader.accept:       'application/json'
	})
	bad_header.set_custom('Origin', 'https://evil.example')!
	bad_resp := srv.handle_http_request(http.Request{
		method: .post
		url:    '/mcp'
		header: bad_header
		data:   '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"x","version":"1"}}}'
	})
	assert bad_resp.status_code == 403

	// Loopback localhost Origin must be accepted with HTTP 200
	mut ok_header := http.new_header_from_map({
		http.CommonHeader.content_type: 'application/json'
		http.CommonHeader.accept:       'application/json'
	})
	ok_header.set_custom('Origin', 'http://127.0.0.1:8080')!
	ok_resp := srv.handle_http_request(http.Request{
		method: .post
		url:    '/mcp'
		header: ok_header
		data:   '{"jsonrpc":"2.0","id":2,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"local","version":"1"}}}'
	})
	assert ok_resp.status_code == 200
}

fn test_server_card_discovery_well_known_and_http_handler() {
	mut srv := new_science_mcp_server()!
	assert srv.server_card_path() == '/mcp/server-card'
	card_json := srv.server_card_json()
	assert card_json.contains(mcp.server_card_schema_url)
	assert card_json.contains('io.github.vlang-science/science-mcp')
	assert card_json.contains('0.2.0')
	assert card_json.contains('2025-11-25')
	assert card_json.contains('2026-07-28')

	// Native vlib/mcp path
	resp := srv.handle_http_request(http.Request{
		method: .get
		url:    '/mcp/server-card'
		header: http.new_header_from_map({
			http.CommonHeader.accept: 'application/json'
		})
	})
	assert resp.status_code == 200
	assert resp.body.contains('io.github.vlang-science/science-mcp')
	assert resp.body.contains('streamable-http')

	// Well-known discovery alias via mounted http_handler()
	mut handler := srv.http_handler()
	wk_resp := handler.handle(http.Request{
		method: .get
		url:    well_known_server_card_path
		header: http.new_header_from_map({
			http.CommonHeader.accept: 'application/json'
		})
	})
	assert wk_resp.status_code == 200
	assert wk_resp.body.contains('io.github.vlang-science/science-mcp')
}

fn test_http_rate_limit_and_prometheus_metrics() {
	mut srv := new_science_mcp_server(
		rate_limit: ratelimit.TokenBucketConfig{
			rate_per_sec: 1.0
			burst:        2
		}
	)!
	req := http.Request{
		method: .get
		url:    '/mcp/server-card'
		header: http.new_header_from_map({
			http.CommonHeader.accept: 'application/json'
		})
	}
	assert srv.handle_http_request(req).status_code == 200
	assert srv.handle_http_request(req).status_code == 200
	limited := srv.handle_http_request(req)
	assert limited.status_code == 429
	assert limited.body.contains('-32029')

	stats := srv.rate_limit_stats()
	assert stats.allowed == 2
	assert stats.denied == 1

	prom := srv.metrics_prometheus()
	assert prom.contains('science_mcp_http_requests_total')
	assert prom.contains('science_mcp_rate_limit_denied_total')
	assert prom.contains('status="429"')
}

fn test_2026_server_discover_tasks_and_module_resource_template() {
	mut srv := new_science_mcp_server()!
	mut client26 := srv.connect_in_process_2026('discover-client', '0.2.0')
	defer {
		client26.close()
	}
	disc := client26.request_message('server/discover', mcp.empty_object)!
	assert disc.error.code == 0
	assert disc.result.contains('2025-11-25')
	assert disc.result.contains('2026-07-28')
	assert disc.result.contains(mcp.tasks_extension)
	assert disc.result.contains(mcp.ui_extension)

	mod_res := client26.request_message('resources/read', {
		'uri': 'vlang-science://module/vsl'
	})!
	assert mod_res.error.code == 0
	mod_env := json.decode[ReadResourceEnvelope](mod_res.result)!
	assert mod_env.contents.len == 1
	assert mod_env.contents[0].text.contains('"repo":"vsl"')

	// Verify 2026-07-28 async MCP Task execution on a task-capable compute tool (vql_qec_decode)
	task_meta := '"_meta":{"${mcp.meta_protocol_version_key}":"${mcp.protocol_version_2026_07_28}","${mcp.meta_client_capabilities_key}":{"extensions":{"${mcp.tasks_extension}":{}}}}'
	mut hdr := http.new_header_from_map({
		http.CommonHeader.content_type: 'application/json'
		http.CommonHeader.accept:       'application/json, text/event-stream'
	})
	hdr.add_custom('MCP-Protocol-Version', mcp.protocol_version_2026_07_28)!
	hdr.add_custom('Mcp-Method', 'tools/call')!
	hdr.add_custom('Mcp-Name', 'vql_qec_decode')!
	create_resp := srv.handle_http_request(http.Request{
		method: .post
		url:    '/mcp'
		header: hdr
		data:   '{"jsonrpc":"2.0","id":"task-1","method":"tools/call","params":{"name":"vql_qec_decode","arguments":{"code":"bit_flip_3","decoder":"mwpm","shots":20,"seed":7},${task_meta}}}'
	})
	assert create_resp.status_code == 200, 'unexpected task status ${create_resp.status_code}: ${create_resp.body}'
	assert create_resp.body.contains('"resultType":"task"')
	create_env := json.decode[json.Any](create_resp.body)!.as_map()
	res_obj := (create_env['result'] or { json.Any(map[string]json.Any{}) }).as_map()
	task_id := (res_obj['taskId'] or { json.Any('') }).str()
	assert task_id != ''

	mut completed := false
	for _ in 0 .. 40 {
		mut poll_hdr := http.new_header_from_map({
			http.CommonHeader.content_type: 'application/json'
			http.CommonHeader.accept:       'application/json, text/event-stream'
		})
		poll_hdr.add_custom('MCP-Protocol-Version', mcp.protocol_version_2026_07_28)!
		poll_hdr.add_custom('Mcp-Method', 'tasks/get')!
		poll_hdr.add_custom('Mcp-Name', task_id)!
		poll_resp := srv.handle_http_request(http.Request{
			method: .post
			url:    '/mcp'
			header: poll_hdr
			data:   '{"jsonrpc":"2.0","id":"task-get","method":"tasks/get","params":{"taskId":"${task_id}",${task_meta}}}'
		})
		if poll_resp.status_code == 200 && poll_resp.body.contains('"status":"completed"') {
			assert poll_resp.body.contains('logical_error_rate')
			completed = true
			break
		}
		time.sleep(25 * time.millisecond)
	}
	assert completed, 'expected async MCP task ${task_id} to complete'
}
