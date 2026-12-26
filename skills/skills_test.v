module skills

import mcp

fn test_default_skill_specs_are_valid_and_version_aware() {
	specs := default_skill_specs()
	assert specs.len == 8
	mut names := []string{}
	for spec in specs {
		assert spec.name.len > 0
		assert spec.version == '0.2.0'
		assert spec.markdown.starts_with('---\nname: ${spec.name}')
		names << spec.name
	}
	for required in ['vlang-science-ecosystem', 'vsl-vtl-numerical', 'vdl-data-sketches',
		'vql-vpqc-quantum-crypto', 'llama-gguf-local-llm', 'langchainv-agents-evals',
		'vsciml-vsim-bounded-tools', 'studio-workbench-bridge'] {
		assert required in names
	}
}

fn test_register_default_skills_populates_mcp_server() {
	mut srv := mcp.new_server(
		name:                  'skills-test'
		version:               '0.2.0'
		enable_skills:         true
		enable_directory_read: true
	)
	register_default_skills(mut srv)!
	assert skill_uri(default_skill_specs()[0]) == 'skill://vlang-science/vlang-science-ecosystem/SKILL.md'
}
