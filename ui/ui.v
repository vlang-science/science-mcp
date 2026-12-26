module ui

import mcp
import v.embed_file

// embedded_views bundles all self-contained, zero-CDN, WCAG 2.2 AA MCP App HTML views via `$embed_dir`.
const embedded_views = $embed_dir('views')

// UiViewSpec describes one embedded MCP Apps `ui://vlang-science/*` interactive view.
pub struct UiViewSpec {
pub:
	slug        string
	uri         string
	name        string
	title       string
	description string
	file_name   string
}

// strict_ui_meta returns the default restrictive MCP Apps CSP and border metadata (zero external network access).
pub fn strict_ui_meta() mcp.UiResourceMeta {
	return mcp.UiResourceMeta{
		csp:            mcp.UiCsp{
			connect_domains:  []string{}
			resource_domains: []string{}
			frame_domains:    []string{}
			base_uri_domains: []string{}
		}
		prefers_border: true
	}
}

// default_ui_views returns the 10 embedded Vlang Science MCP App view descriptors.
pub fn default_ui_views() []UiViewSpec {
	return [
		UiViewSpec{
			slug:        'workbench'
			uri:         'ui://vlang-science/workbench'
			name:        'vlang-science-workbench'
			title:       'Vlang Science Studio Workbench'
			description: 'Interactive Studio notebook inspector, pipeline DAG validator, and 10-domain catalog.'
			file_name:   'workbench.html'
		},
		UiViewSpec{
			slug:        'vsl'
			uri:         'ui://vlang-science/vsl'
			name:        'vlang-science-vsl'
			title:       'VSL Numerical & Spectral View'
			description: 'Linear algebra, ODE trajectories, FFT spectra, statistical inference, and classical ML viewer.'
			file_name:   'vsl.html'
		},
		UiViewSpec{
			slug:        'vtl'
			uri:         'ui://vlang-science/vtl'
			name:        'vlang-science-vtl'
			title:       'VTL Tensor & Autograd Inspector'
			description: 'Tensor SVD spectrum, covariance, autograd gradcheck, and neural layer FLOP viewer.'
			file_name:   'vtl.html'
		},
		UiViewSpec{
			slug:        'vdl'
			uri:         'ui://vlang-science/vdl'
			name:        'vlang-science-vdl'
			title:       'VDL DataFrame & Sketch Explorer'
			description: 'Columnar CSV/JSONL/Parquet schema, LazyFrame plan, and HyperLogLog/SpaceSaving sketch viewer.'
			file_name:   'vdl.html'
		},
		UiViewSpec{
			slug:        'vql'
			uri:         'ui://vlang-science/vql'
			name:        'vlang-science-vql'
			title:       'VQL Quantum & QEC Workbench'
			description: 'Statevector, density matrix, QASM 3 analysis, QEC decoder, and variational VQE/QAOA viewer.'
			file_name:   'vql.html'
		},
		UiViewSpec{
			slug:        'vpqc'
			uri:         'ui://vlang-science/vpqc'
			name:        'vlang-science-vpqc'
			title:       'VPQC Post-Quantum Auditor'
			description: 'Zero-secret FIPS 203/204/205 parameter inspector and NIST IR 8547 migration readiness dashboard.'
			file_name:   'vpqc.html'
		},
		UiViewSpec{
			slug:        'llm'
			uri:         'ui://vlang-science/llm'
			name:        'vlang-science-llm'
			title:       'llama.v GGUF & Memory Inspector'
			description: 'GGUF header metadata, tensor quantization map, and KV-cache memory budget breakdown.'
			file_name:   'llm.html'
		},
		UiViewSpec{
			slug:        'langchain'
			uri:         'ui://vlang-science/langchain'
			name:        'vlang-science-langchain'
			title:       'LangChainV Prompt, LSH & Trace View'
			description: 'Prompt rendering, LSH/SimHash similarity, evaluation grades, and secret-redacted OTLP traces.'
			file_name:   'langchain.html'
		},
		UiViewSpec{
			slug:        'vsciml'
			uri:         'ui://vlang-science/vsciml'
			name:        'vlang-science-vsciml'
			title:       'VSciML Physics-Informed & UQ View'
			description: 'PINN curves, Neural ODE adjoint sensitivities, SINDy equations, and Bayesian Laplace UQ viewer.'
			file_name:   'vsciml.html'
		},
		UiViewSpec{
			slug:        'vsim'
			uri:         'ui://vlang-science/vsim'
			name:        'vlang-science-vsim'
			title:       'VSim Simulation-Only Control View'
			description: 'Simulation-only robotics rollouts, MPC/RL metrics, and SafetyInterlock envelope monitor.'
			file_name:   'vsim.html'
		},
	]
}

// render_ui_view returns the embedded HTML document for the given view slug or file name.
pub fn render_ui_view(slug_or_file string) !string {
	file_name := if slug_or_file.ends_with('.html') {
		slug_or_file
	} else {
		'${slug_or_file}.html'
	}
	raw := embedded_views.read_file(file_name) or {
		return error('ui.render_ui_view: unknown embedded MCP App view `${slug_or_file}`')
	}
	return raw.bytestr()
}

// register_default_ui_resources registers all 10 WCAG 2.2 AA `ui://vlang-science/*` MCP Apps on `srv`.
pub fn register_default_ui_resources(mut srv mcp.Server) ![]string {
	views := default_ui_views()
	meta := strict_ui_meta()
	mut uris := []string{cap: views.len}
	for spec in views {
		html := render_ui_view(spec.file_name)!
		view_uri := spec.uri
		srv.add_ui_resource(mcp.Resource{
			uri:         spec.uri
			name:        spec.name
			title:       spec.title
			description: spec.description
			mime_type:   mcp.ui_resource_mime_type
			size:        html.len
			annotations: mcp.Annotations{
				audience: ['user']
				priority: 0.7
			}
		}, meta, fn [html, meta, view_uri] (_ mcp.Context, req_uri string) !mcp.ReadResourceResult {
			target := if req_uri != '' { req_uri } else { view_uri }
			return mcp.ui_html_result(target, html, meta)
		})!
		uris << spec.uri
	}
	return uris
}
