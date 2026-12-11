module main

import os
import science_mcp.server
import science_mcp.tools

fn main() {
	mut srv := server.new_science_mcp_server(workspace_root: os.getwd()) or { panic(err) }

	mut client := srv.connect_in_process_2026('skills-demo-2026', '0.1.0')
	defer {
		client.close()
	}
	init := client.initialize() or { panic(err) }
	println('Stateless 2026-07-28 discovery OK (${init.protocol_version})')

	skills_list := client.list_skills() or { panic(err) }
	println('Registered skills (${skills_list.skills.len}):')
	for sk in skills_list.skills {
		println('  - ${sk.uri}')
	}

	first_skill := client.get_skill(skills_list.skills[0].uri) or { panic(err) }
	println('Fetched skill frontmatter: ${first_skill.skill.frontmatter}')

	maturity := client.request_message('resources/read', {
		'uri': 'vlang-science://backends/maturity'
	}) or {
		panic(err)
	}
	println('Backends maturity resource: ${maturity.result}')

	lc_tools := tools.to_langchain_tools(srv.policy) or { panic(err) }
	println('Exported ${lc_tools.len} LangChainV-compatible bounded tools')
}
