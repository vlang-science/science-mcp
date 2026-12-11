// Standalone Science MCP server entrypoint.
//
// Usage:
//   (no args)              print usage and the registered tool names, exit 0
//   --stdio                serve MCP over stdio (newline-delimited JSON-RPC)
//   --http 127.0.0.1:PORT  serve MCP over Streamable HTTP on loopback
//
// This is the binary MCP clients and registries launch, e.g.:
//   { "command": "science-mcp", "args": ["--stdio"] }
module main

import os
import science_mcp.server

fn main() {
	mut srv := server.new_science_mcp_server(workspace_root: os.getwd()) or { panic(err) }
	args := os.args[1..]
	if '--stdio' in args {
		srv.serve_stdio() or { panic(err) }
		return
	}
	idx := args.index('--http')
	if idx >= 0 {
		if idx + 1 >= args.len {
			eprintln('usage: --http 127.0.0.1:<port>')
			exit(2)
		}
		srv.serve_http(args[idx + 1]) or { panic(err) }
		return
	}
	println('Science MCP server (Vlang Science)')
	println('  --stdio                serve MCP over stdio')
	println('  --http 127.0.0.1:PORT  serve MCP over Streamable HTTP')
	println('Tools: ${srv.list_tool_names().join(', ')}')
}
