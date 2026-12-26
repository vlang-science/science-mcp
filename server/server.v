module server

import json2 as json
import mcp
import metrics
import net.http
import os
import ratelimit
import science_mcp.resources
import science_mcp.skills
import science_mcp.tools
import science_mcp.ui

// well_known_server_card_path is the standard well-known discovery endpoint alias for the MCP Server Card.
pub const well_known_server_card_path = '/.well-known/mcp/server-card.json'

// ServerConfig configures a bounded `ScienceMCPServer` built on V `0.5.3` `vlib/mcp`.
@[params]
pub struct ServerConfig {
pub:
	name                    string = 'science-mcp'
	version                 string = '0.2.0'
	title                   string = 'Vlang Science MCP Server'
	description             string = 'Bounded, typed scientific tools, MCP Apps, read-only resources, and agent skills for Vlang Science'
	server_card_name        string = 'io.github.vlang-science/science-mcp'
	server_card_description string = 'Scientific computing tools for AI agents, powered by Vlang Science (V).'
	website_url             string = 'https://vlang-science.github.io/science-mcp/'
	http_path               string = '/mcp'
	allowed_origins         []string
	enable_skills           bool = true
	enable_directory_read   bool = true
	enable_logging          bool = true
	enable_tasks            bool = true
	enable_ui               bool = true
	rate_limit              ?ratelimit.TokenBucketConfig
	workspace_root          string
	vmodules_roots          []string
	tool_policy             ?tools.ToolPolicy
}

// ScienceMCPServer wraps `vlib/mcp` (`2025-11-25` & `2026-07-28`) with bounded scientific tools, Tasks, MCP Apps, and zero default arbitrary execution.
@[heap]
pub struct ScienceMCPServer {
pub mut:
	mcp_server          mcp.Server
	policy              tools.ToolPolicy
	registered_tools    []string
	registered_ui_views []string
	metrics_registry    &metrics.Registry = metrics.new_registry()
	rate_limiter        ?&ratelimit.TokenBucket
}

// ScienceMcpHttpHandler adapts `ScienceMCPServer` to `net.http.Handler` for in-process mounting (e.g. Vlang Science Studio).
pub struct ScienceMcpHttpHandler {
pub mut:
	server &ScienceMCPServer
}

// handle routes an incoming HTTP request through `ScienceMCPServer.handle_http_request`.
pub fn (mut h ScienceMcpHttpHandler) handle(req http.Request) http.Response {
	return h.server.handle_http_request(req)
}

// new_science_mcp_server constructs and configures a `ScienceMCPServer` with all default bounded tools, MCP Apps, resources, completions, prompts, and skills.
pub fn new_science_mcp_server(cfg ServerConfig) !&ScienceMCPServer {
	ws_root := if cfg.workspace_root.trim_space() != '' {
		cfg.workspace_root
	} else {
		os.getwd()
	}
	vmod_roots := if cfg.vmodules_roots.len > 0 {
		cfg.vmodules_roots.clone()
	} else {
		resources.default_vmodules_roots()
	}
	policy := if custom := cfg.tool_policy {
		tools.ToolPolicy{
			workspace_root:         if custom.workspace_root.trim_space() != '' {
				custom.workspace_root
			} else {
				ws_root
			}
			vmodules_roots:         if custom.vmodules_roots.len > 0 {
				custom.vmodules_roots
			} else {
				vmod_roots
			}
			max_matrix_dim:         custom.max_matrix_dim
			max_ode_steps:          custom.max_ode_steps
			max_fft_len:            custom.max_fft_len
			max_stats_len:          custom.max_stats_len
			max_tensor_elems:       custom.max_tensor_elems
			max_statevector_qubits: custom.max_statevector_qubits
			max_density_qubits:     custom.max_density_qubits
			max_stabilizer_qubits:  custom.max_stabilizer_qubits
			max_circuit_gates:      custom.max_circuit_gates
			max_shots:              custom.max_shots
			max_qec_shots:          custom.max_qec_shots
			max_pinn_epochs:        custom.max_pinn_epochs
			max_pinn_collocation:   custom.max_pinn_collocation
			max_pinn_hidden_dim:    custom.max_pinn_hidden_dim
			max_sim_steps:          custom.max_sim_steps
			max_rl_episodes:        custom.max_rl_episodes
			max_csv_bytes:          custom.max_csv_bytes
			max_query_rows:         custom.max_query_rows
			max_audit_files:        custom.max_audit_files
			max_gguf_header_bytes:  custom.max_gguf_header_bytes
			max_docs:               custom.max_docs
			max_notebook_cells:     custom.max_notebook_cells
			max_pipeline_nodes:     custom.max_pipeline_nodes
		}
	} else {
		tools.ToolPolicy{
			workspace_root: ws_root
			vmodules_roots: vmod_roots
		}
	}

	mut srv := mcp.new_server(
		name:                  cfg.name
		version:               cfg.version
		title:                 cfg.title
		description:           cfg.description
		website_url:           cfg.website_url
		protocol_version:      mcp.protocol_version_2025_11_25
		supported_versions:    [mcp.protocol_version_2025_11_25, mcp.protocol_version_2026_07_28]
		instructions:          'Science MCP exposes 32 strictly bounded, typed scientific tools across all 10 Vlang Science domains (vsl, vtl, vdl, vql, vpqc, llama.v, langchainv, vsciml, vsim, studio), interactive WCAG 2.2 AA MCP Apps (ui://vlang-science/*), async Tasks, read-only ecosystem resources, and agent skills. Arbitrary shell or code execution tools are disabled by design.'
		http_path:             cfg.http_path
		allowed_origins:       cfg.allowed_origins
		enable_logging:        cfg.enable_logging
		enable_skills:         cfg.enable_skills
		enable_directory_read: cfg.enable_directory_read
		enable_tasks:          cfg.enable_tasks
		enable_ui:             cfg.enable_ui
	)

	srv.set_server_card(mcp.ServerCard{
		schema:      mcp.server_card_schema_url
		name:        cfg.server_card_name
		version:     cfg.version
		description: cfg.server_card_description
		title:       cfg.title
		website_url: cfg.website_url
		remotes:     [
			mcp.ServerCardRemote{
				type_:                       'streamable-http'
				url:                         '{endpoint}' + cfg.http_path
				supported_protocol_versions: [
					mcp.protocol_version_2025_11_25,
					mcp.protocol_version_2026_07_28,
				]
			},
		]
	})!

	registered := tools.register_default_tools(mut srv, policy)!
	for tname in registered {
		if tools.is_forbidden_exec_tool(tname) {
			return error('server.new_science_mcp_server: forbidden tool `${tname}` detected')
		}
	}
	resources.register_default_resources(mut srv, vmodules_roots: vmod_roots)!
	resources.register_default_prompts(mut srv)!
	resources.register_default_completions(mut srv)!
	mut ui_views := []string{}
	if cfg.enable_ui {
		ui_views = ui.register_default_ui_resources(mut srv)!
	}
	if cfg.enable_skills {
		skills.register_default_skills(mut srv)!
	}

	mut reg := metrics.new_registry()
	mut req_counter := reg.counter('science_mcp_http_requests_total')
	_ = req_counter
	mut rl := if rl_cfg := cfg.rate_limit {
		?&ratelimit.TokenBucket(ratelimit.new_token_bucket(rl_cfg))
	} else {
		none
	}

	return &ScienceMCPServer{
		mcp_server:          srv
		policy:              policy
		registered_tools:    registered
		registered_ui_views: ui_views
		metrics_registry:    reg
		rate_limiter:        rl
	}
}

// serve_stdio runs the newline-delimited JSON-RPC stdio transport loop.
pub fn (mut s ScienceMCPServer) serve_stdio() ! {
	s.mcp_server.serve_stdio()!
}

// serve_http runs the Streamable HTTP MCP endpoint on `addr` (recommended `127.0.0.1:<port>`).
pub fn (mut s ScienceMCPServer) serve_http(addr string) ! {
	s.mcp_server.serve_http(addr)!
}

// wait_till_running blocks until the embedded HTTP listener starts accepting connections.
pub fn (mut s ScienceMCPServer) wait_till_running(params http.WaitTillRunningParams) !int {
	return s.mcp_server.wait_till_running(params)
}

// close stops the embedded HTTP listener if active.
pub fn (mut s ScienceMCPServer) close() {
	s.mcp_server.close()
}

// handle_http_request dispatches a single HTTP MCP request (including `/.well-known/mcp/server-card.json`, Origin validation, optional rate limiting, and metrics).
pub fn (mut s ScienceMCPServer) handle_http_request(req http.Request) http.Response {
	if mut limiter := s.rate_limiter {
		if !limiter.allow() {
			mut denied := s.metrics_registry.counter('science_mcp_rate_limit_denied_total')
			denied.add(1.0, {
				'method': req.method.str()
			})
			mut total := s.metrics_registry.counter('science_mcp_http_requests_total')
			total.add(1.0, {
				'method': req.method.str()
				'status': '429'
			})
			mut resp := http.Response{
				header: http.new_header_from_map({
					http.CommonHeader.content_type: 'application/json'
				})
				body:   '{"jsonrpc":"2.0","id":null,"error":{"code":-32029,"message":"rate limit exceeded"}}'
			}
			resp.set_status(.too_many_requests)
			return resp
		}
	}

	// Alias `/.well-known/mcp/server-card.json` onto the validated Server Card handler.
	req_path := req.url.all_before('?')
	if req.method == .get && req_path == well_known_server_card_path {
		mut resp := http.Response{
			header: http.new_header_from_map({
				http.CommonHeader.content_type:  'application/json'
				http.CommonHeader.cache_control: 'public, max-age=60'
			})
			body:   s.server_card_json()
		}
		resp.set_status(.ok)
		mut total := s.metrics_registry.counter('science_mcp_http_requests_total')
		total.add(1.0, {
			'method': req.method.str()
			'status': '200'
		})
		return resp
	}

	resp := s.mcp_server.handle_http_request(req)
	mut total := s.metrics_registry.counter('science_mcp_http_requests_total')
	total.add(1.0, {
		'method': req.method.str()
		'status': resp.status_code.str()
	})
	return resp
}

// http_handler returns an `http.Handler` for mounting Science MCP (including metrics, rate limiting, and `/.well-known/mcp/server-card.json`) inside an existing HTTP server such as Vlang Science Studio.
pub fn (mut s ScienceMCPServer) http_handler() http.Handler {
	return ScienceMcpHttpHandler{
		server: s
	}
}

// server_card_path returns the HTTP discovery endpoint path for the MCP Server Card.
pub fn (s &ScienceMCPServer) server_card_path() string {
	return s.mcp_server.server_card_path()
}

// server_card_json renders the validated MCP Server Card JSON metadata document.
pub fn (s &ScienceMCPServer) server_card_json() string {
	return s.mcp_server.server_card_json()
}

// metrics_prometheus renders Science MCP counters in Prometheus text exposition format.
pub fn (mut s ScienceMCPServer) metrics_prometheus() string {
	return s.metrics_registry.to_prometheus()
}

// rate_limit_stats returns allowed and denied counts from the configured token-bucket rate limiter.
pub fn (s &ScienceMCPServer) rate_limit_stats() ratelimit.BucketStats {
	if limiter := s.rate_limiter {
		return limiter.stats()
	}
	return ratelimit.BucketStats{}
}

// list_tool_names returns the registered MCP tool identifiers.
pub fn (s &ScienceMCPServer) list_tool_names() []string {
	return s.registered_tools.clone()
}

// list_ui_views returns the registered `ui://vlang-science/*` MCP Apps view URIs.
pub fn (s &ScienceMCPServer) list_ui_views() []string {
	return s.registered_ui_views.clone()
}

// InProcessTransport bridges an `mcp.Client` directly to `ScienceMCPServer` via `handle_http_request` without sockets.
pub struct InProcessTransport {
pub mut:
	server         &ScienceMCPServer
	http_path      string = '/mcp'
	stateless_2026 bool
	session_id     string
	responses      []string
	closed         bool
}

// send dispatches one JSON-RPC message to the in-process `ScienceMCPServer`.
pub fn (mut t InProcessTransport) send(message string) ! {
	if t.closed {
		return error('server.InProcessTransport: transport is closed')
	}
	mut header := http.new_header_from_map({
		http.CommonHeader.content_type: 'application/json'
		http.CommonHeader.accept:       'application/json, text/event-stream'
	})
	if t.stateless_2026 {
		header.add_custom('MCP-Protocol-Version', mcp.protocol_version_2026_07_28) or {}
		req_msg := mcp.decode_request(message) or { mcp.Request{} }
		if req_msg.method != '' {
			header.add_custom('Mcp-Method', req_msg.method) or {}
			if req_msg.method in ['tools/call', 'prompts/get'] {
				p := json.decode[json.Any](req_msg.params) or { json.Any(map[string]json.Any{}) }
				if name_val := p.as_map()['name'] {
					header.add_custom('Mcp-Name', name_val.str()) or {}
				}
			} else if req_msg.method == 'resources/read' {
				p := json.decode[json.Any](req_msg.params) or { json.Any(map[string]json.Any{}) }
				if uri_val := p.as_map()['uri'] {
					header.add_custom('Mcp-Name', uri_val.str()) or {}
				}
			} else if req_msg.method in ['tasks/get', 'tasks/update', 'tasks/cancel'] {
				p := json.decode[json.Any](req_msg.params) or { json.Any(map[string]json.Any{}) }
				if tid_val := p.as_map()['taskId'] {
					header.add_custom('Mcp-Name', tid_val.str()) or {}
				}
			}
		}
	} else if t.session_id != '' {
		header.add_custom('MCP-Session-Id', t.session_id) or {}
	}
	req := http.Request{
		method: .post
		url:    t.http_path
		header: header
		data:   message
	}
	resp := t.server.handle_http_request(req)
	if !t.stateless_2026 {
		if sid := resp.header.get_custom('MCP-Session-Id') {
			if sid != '' {
				t.session_id = sid
			}
		}
	}
	body := resp.body.trim_space()
	if body != '' {
		t.responses << body
	} else if resp.status_code >= 400 {
		return error('server.InProcessTransport: HTTP ${resp.status_code} without response body')
	}
}

// receive pops the next queued JSON-RPC response from the in-process transport.
pub fn (mut t InProcessTransport) receive() !string {
	if t.responses.len == 0 {
		return error('server.InProcessTransport: no responses queued')
	}
	msg := t.responses[0]
	t.responses = if t.responses.len == 1 {
		[]string{}
	} else {
		t.responses[1..].clone()
	}
	return msg
}

// close marks the in-process transport closed.
pub fn (mut t InProcessTransport) close() {
	t.closed = true
}

// connect_in_process returns an `mcp.Client` (2025-11-25) wired in-process to `ScienceMCPServer`.
pub fn (mut s ScienceMCPServer) connect_in_process(client_name string, client_version string) mcp.Client {
	mut transport := &InProcessTransport{
		server: s
	}
	return mcp.new_client(transport, mcp.ClientConfig{
		client_info: mcp.Implementation{
			name:    client_name
			version: client_version
		}
	})
}

// connect_in_process_2026 returns a sessionless `mcp.Client` (2026-07-28) wired in-process to `ScienceMCPServer`.
pub fn (mut s ScienceMCPServer) connect_in_process_2026(client_name string, client_version string) mcp.Client {
	mut transport := &InProcessTransport{
		server:         s
		stateless_2026: true
	}
	return mcp.new_client(transport, mcp.ClientConfig{
		protocol_version: mcp.protocol_version_2026_07_28
		stateless_2026:   true
		client_info:      mcp.Implementation{
			name:    client_name
			version: client_version
		}
	})
}
