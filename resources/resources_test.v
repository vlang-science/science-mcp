module resources

import mcp

fn test_ecosystem_matrix_and_maturity_json_contents() {
	matrix := ecosystem_matrix_json(default_vmodules_roots())
	assert matrix.contains('"ecosystem":"vlang-science"')
	assert matrix.contains('"server":"science-mcp"')
	assert matrix.contains('"server_version":"0.2.0"')
	assert matrix.contains('"2025-11-25"')
	assert matrix.contains('"2026-07-28"')
	assert matrix.contains(mcp.tasks_extension)
	assert matrix.contains(mcp.ui_extension)
	assert matrix.contains('"vsl"')
	assert matrix.contains('"vdl"')
	assert matrix.contains('"llama.v"')
	assert matrix.contains('"science_mcp"')

	adrs := adrs_index_json()
	assert adrs.contains('ADR-008')
	assert adrs.contains('science-mcp/ADR-001')

	maturity := backends_maturity_json()
	assert maturity.contains('hardware-unverified')
	assert maturity.contains('draft-unaudited')
	assert maturity.contains('simulation_only')
}

fn test_register_default_resources_prompts_and_completions() {
	mut srv := mcp.new_server(name: 'res-test', version: '0.2.0')
	register_default_resources(mut srv, ResourcePolicy{})!
	register_default_prompts(mut srv)!
	register_default_completions(mut srv)!
}
