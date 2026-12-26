module ui

import mcp

fn test_embedded_ui_views_wcag_zero_cdn_and_registration() {
	views := default_ui_views()
	assert views.len == 10

	mut expected_slugs := [
		'workbench',
		'vsl',
		'vtl',
		'vdl',
		'vql',
		'vpqc',
		'llm',
		'langchain',
		'vsciml',
		'vsim',
	]
	for spec in views {
		assert spec.slug in expected_slugs
		assert spec.uri == 'ui://vlang-science/${spec.slug}'
		html := render_ui_view(spec.slug)!
		assert html.contains('<!DOCTYPE html>')
		assert html.contains('<html lang="en">')
		assert html.contains('<main>')
		assert html.contains('aria-live="polite"')
		assert html.contains(':focus-visible')
		assert html.contains('ui/initialize')
		assert html.contains('ui/notifications/tool-result')
		// Strict zero-CDN invariant: no external script/stylesheet URLs
		assert !html.contains('http://')
		assert !html.contains('https://')
	}

	meta := strict_ui_meta()
	csp := meta.csp or { panic('expected strict UiCsp') }
	assert csp.connect_domains.len == 0
	assert csp.resource_domains.len == 0
	assert csp.frame_domains.len == 0

	mut srv := mcp.new_server(
		name:      'ui-test'
		version:   '0.2.0'
		enable_ui: true
	)
	registered := register_default_ui_resources(mut srv)!
	assert registered.len == 10
	assert 'ui://vlang-science/workbench' in registered
	assert 'ui://vlang-science/vpqc' in registered
}
