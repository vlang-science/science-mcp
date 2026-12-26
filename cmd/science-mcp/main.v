module main

import flag
import json2 as json
import os
import science_mcp.server

const cli_version = '0.2.0'

fn main() {
	mut fp := flag.new_flag_parser(os.args)
	fp.application('science-mcp')
	fp.version(cli_version)
	fp.description('Bounded, typed Vlang Science Model Context Protocol server (stdio + Streamable HTTP/SSE + MCP Apps + Tasks).')
	fp.skip_executable()

	run_stdio := fp.bool('stdio', 0, false, 'Run over newline-delimited JSON-RPC stdio transport (stdout reserved for MCP frames)')
	http_addr := fp.string('http', 0, '', 'Listen on Streamable HTTP/SSE address (e.g. 127.0.0.1:7337)')
	http_path := fp.string('http-path', 0, '/mcp', 'HTTP mount path for Streamable HTTP MCP endpoint')
	workspace := fp.string('workspace', 0, os.getwd(), 'Allowlisted workspace root for read-only dataset/notebook/audit tools')
	allow_origin := fp.string('allow-origin', 0, '', 'Optional comma-separated HTTP Origin allowlist (default: loopback only)')
	show_server_card := fp.bool('server-card', 0, false, 'Print validated MCP Server Card JSON and exit')
	list_tools := fp.bool('list-tools', 0, false, 'Print registered bounded MCP tools as JSON and exit')
	list_ui := fp.bool('list-ui', 0, false, 'Print embedded WCAG 2.2 AA MCP Apps (ui://) URIs as JSON and exit')
	no_ui := fp.bool('no-ui', 0, false, 'Disable embedded MCP Apps ui:// resources')
	no_tasks := fp.bool('no-tasks', 0, false, 'Disable MCP async Tasks extension')
	show_version := fp.bool('version', `v`, false, 'Print Science MCP version and exit')

	additional := fp.finalize() or {
		eprintln('science-mcp: ${err}')
		eprintln(fp.usage())
		exit(2)
	}
	if additional.len > 0 {
		eprintln('science-mcp: unexpected positional arguments: ${additional.join(', ')}')
		eprintln(fp.usage())
		exit(2)
	}

	if show_version {
		println('science-mcp ${cli_version}')
		return
	}

	mut origins := []string{}
	if allow_origin.trim_space() != '' {
		for part in allow_origin.split(',') {
			trimmed := part.trim_space()
			if trimmed != '' {
				origins << trimmed
			}
		}
	}

	mut srv := server.new_science_mcp_server(
		version:         cli_version
		workspace_root:  workspace
		http_path:       http_path
		allowed_origins: origins
		enable_ui:       !no_ui
		enable_tasks:    !no_tasks
	) or {
		eprintln('science-mcp: failed to initialize server: ${err}')
		exit(1)
	}

	if show_server_card {
		println(srv.server_card_json())
		return
	}

	if list_tools {
		names := srv.list_tool_names()
		println(json.encode({
			'version': json.Any(cli_version)
			'count':   json.Any(names.len)
			'tools':   json.Any(names.map(json.Any(it)))
		}))
		return
	}

	if list_ui {
		views := srv.list_ui_views()
		println(json.encode({
			'version':  json.Any(cli_version)
			'count':    json.Any(views.len)
			'ui_views': json.Any(views.map(json.Any(it)))
		}))
		return
	}

	if run_stdio && http_addr.trim_space() != '' {
		eprintln('science-mcp: specify either --stdio or --http <addr>, not both')
		exit(2)
	}

	if http_addr.trim_space() != '' {
		eprintln('science-mcp v${cli_version} listening on http://${http_addr}${http_path} (${srv.list_tool_names().len} tools, ${srv.list_ui_views().len} MCP Apps)')
		srv.serve_http(http_addr) or {
			eprintln('science-mcp: HTTP server failed: ${err}')
			exit(1)
		}
		return
	}

	if run_stdio {
		eprintln('science-mcp v${cli_version} serving MCP over stdio (${srv.list_tool_names().len} tools, ${srv.list_ui_views().len} MCP Apps)')
		srv.serve_stdio() or {
			eprintln('science-mcp: stdio server failed: ${err}')
			exit(1)
		}
		return
	}

	println(fp.usage())
}
