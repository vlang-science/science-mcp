module resources

import json2 as json
import mcp
import os

// ResourcePolicy configures read-only MCP resource discovery across VMODULES roots.
@[params]
pub struct ResourcePolicy {
pub:
	vmodules_roots []string
}

// ModuleVersionInfo describes the installed version and maturity status of a Vlang Science module.
pub struct ModuleVersionInfo {
pub:
	repo             string
	vmod_name        string
	version          string
	installed        bool
	compute_maturity string
	security_gate    string
}

// default_vmodules_roots returns the ordered VMODULES search directories.
pub fn default_vmodules_roots() []string {
	mut roots := []string{}
	env_roots := os.getenv('VMODULES')
	if env_roots.len > 0 {
		for item in env_roots.split(':') {
			trimmed := item.trim_space()
			if trimmed.len > 0 && trimmed !in roots {
				roots << trimmed
			}
		}
	}
	home_vmod := os.join_path(os.home_dir(), '.vmodules')
	if home_vmod !in roots {
		roots << home_vmod
	}
	return roots
}

fn parse_vmod_field(content string, key string) string {
	for raw_line in content.split_into_lines() {
		trimmed := raw_line.trim_space()
		prefix := '${key}:'
		if trimmed.starts_with(prefix) {
			rest := trimmed[prefix.len..].trim_space()
			if rest.len >= 2 && rest.starts_with("'") && rest.ends_with("'") {
				return rest[1..rest.len - 1]
			}
		}
	}
	return ''
}

fn find_vmod_in_roots(roots []string, candidates []string) (bool, string, string) {
	for root in roots {
		for dir_name in candidates {
			vmod_path := os.join_path(root, dir_name, 'v.mod')
			if os.is_file(vmod_path) {
				content := os.read_file(vmod_path) or { continue }
				name := parse_vmod_field(content, 'name')
				version := parse_vmod_field(content, 'version')
				if version.len > 0 {
					return true, name, version
				}
			}
		}
	}
	return false, '', ''
}

// discover_installed_modules inspects `v.mod` files across `roots` for all Vlang Science modules.
pub fn discover_installed_modules(roots []string) []ModuleVersionInfo {
	search_roots := if roots.len > 0 { roots } else { default_vmodules_roots() }
	specs := [
		['vsl', 'vsl', 'cpu-verified / gpu-hardware-unverified', 'standard'],
		['vtl', 'vtl', 'cpu-verified / gpu-hardware-unverified', 'paired-vsl'],
		['vql', 'vql', 'cpu-pure-v-verified', 'oom-guarded'],
		['vpqc', 'vpqc', 'cpu-pure-v-isolated', 'draft-unaudited-expert-review-required'],
		['llama.v', 'llama_v', 'cpu-pure-v-gguf-inspector', 'bounded-header-read'],
		['langchainv', 'langchainv', 'cpu-verified', 'secret-redacted'],
		['vdl', 'vdl', 'cpu-verified', 'bounded-io'],
		['vsciml', 'vsciml', 'cpu-verified', 'bounded-config'],
		['vsim', 'vsim', 'cpu-verified', 'simulation-only-default'],
		['studio', 'studio', 'desktop-workbench', 'sandbox-policy-default'],
		['science-mcp', 'science_mcp', 'cpu-verified', 'zero-arbitrary-exec-default'],
	]
	mut out := []ModuleVersionInfo{cap: specs.len}
	for spec in specs {
		repo := spec[0]
		expected_name := spec[1]
		mut candidates := [repo]
		if expected_name != repo {
			candidates << expected_name
		}
		installed, parsed_name, parsed_ver := find_vmod_in_roots(search_roots, candidates)
		out << ModuleVersionInfo{
			repo:             repo
			vmod_name:        if parsed_name.len > 0 { parsed_name } else { expected_name }
			version:          if parsed_ver.len > 0 { parsed_ver } else { 'not-installed' }
			installed:        installed
			compute_maturity: spec[2]
			security_gate:    spec[3]
		}
	}
	return out
}

// ecosystem_matrix_json renders the version-aware `vlang-science://ecosystem/matrix` JSON document.
pub fn ecosystem_matrix_json(roots []string) string {
	modules := discover_installed_modules(roots)
	mut mod_objs := []json.Any{cap: modules.len}
	for m in modules {
		mod_objs << json.Any({
			'repo':             json.Any(m.repo)
			'vmod_name':        json.Any(m.vmod_name)
			'version':          json.Any(m.version)
			'installed':        json.Any(m.installed)
			'compute_maturity': json.Any(m.compute_maturity)
			'security_gate':    json.Any(m.security_gate)
		})
	}
	payload := {
		'ecosystem':        json.Any('vlang-science')
		'server':           json.Any('science-mcp')
		'server_version':   json.Any('0.2.0')
		'protocol_support': json.Any([json.Any('2025-11-25'), json.Any('2026-07-28')])
		'extensions':       json.Any([
			json.Any(mcp.tasks_extension),
			json.Any(mcp.ui_extension),
		])
		'modules':          json.Any(mod_objs)
	}
	return json.encode(payload)
}

// adrs_index_json renders the read-only `vlang-science://adrs/index` JSON document.
pub fn adrs_index_json() string {
	adrs := [
		json.Any({
			'id':     json.Any('ADR-001')
			'title':  json.Any('Ecosystem DAG and Module Boundaries')
			'status': json.Any('Accepted')
		}),
		json.Any({
			'id':     json.Any('ADR-002')
			'title':  json.Any('Compute Acceleration and CPU Fallback')
			'status': json.Any('Accepted')
		}),
		json.Any({
			'id':     json.Any('ADR-003')
			'title':  json.Any('VQL Quantum Simulation and QEC Architecture')
			'status': json.Any('Accepted')
		}),
		json.Any({
			'id':     json.Any('ADR-004')
			'title':  json.Any('VPQC Isolation and NIST Compliance')
			'status': json.Any('Accepted')
		}),
		json.Any({
			'id':     json.Any('ADR-005')
			'title':  json.Any('Ecosystem Governance and Repository Creation')
			'status': json.Any('Accepted')
		}),
		json.Any({
			'id':     json.Any('ADR-006')
			'title':  json.Any('LangChainV Migration and AI Framework')
			'status': json.Any('Accepted')
		}),
		json.Any({
			'id':     json.Any('ADR-007')
			'title':  json.Any('VDL DataFrames and VSciML Architecture')
			'status': json.Any('Accepted')
		}),
		json.Any({
			'id':     json.Any('ADR-008')
			'title':  json.Any('Safety, Sandbox, and Actuation Boundaries for Studio, Science MCP, and VSim')
			'status': json.Any('Accepted')
		}),
		json.Any({
			'id':     json.Any('ADR-009')
			'title':  json.Any('VPQC Standards Remediation and Expert Review Gate')
			'status': json.Any('Accepted')
		}),
		json.Any({
			'id':     json.Any('science-mcp/ADR-001')
			'title':  json.Any('Bounded Typed MCP Tools and Zero Arbitrary Code Execution Default')
			'status': json.Any('Accepted')
		}),
	]
	return json.encode({
		'adrs': json.Any(adrs)
	})
}

// backends_maturity_json renders the `vlang-science://backends/maturity` JSON document.
pub fn backends_maturity_json() string {
	return json.encode({
		'cpu_reference': json.Any({
			'status':  json.Any('verified')
			'details': json.Any('Pure-V, OpenBLAS/LAPACK, and V 0.5.3 stdlib verified in CI')
		})
		'gpu_backends':  json.Any({
			'cuda':   json.Any('hardware-unverified')
			'vulkan': json.Any('hardware-unverified')
			'opencl': json.Any('hardware-unverified')
		})
		'vpqc_gate':     json.Any({
			'status':                  json.Any('draft-unaudited')
			'expert_review_required':  json.Any(true)
			'runtime_secrets_exposed': json.Any(false)
		})
		'vsim_safety':   json.Any({
			'default_mode':       json.Any('simulation_only')
			'hardware_actuation': json.Any('disabled')
		})
	})
}

// register_default_resources registers the read-only Vlang Science MCP resources and templates.
pub fn register_default_resources(mut srv mcp.Server, policy ResourcePolicy) ! {
	roots := if policy.vmodules_roots.len > 0 {
		policy.vmodules_roots.clone()
	} else {
		default_vmodules_roots()
	}
	srv.add_resource(mcp.Resource{
		uri:         'vlang-science://ecosystem/matrix'
		name:        'ecosystem-matrix'
		title:       'Vlang Science Ecosystem Matrix'
		description: 'Installed v.mod versions, dependency pins, compute maturity tiers, and security gates.'
		mime_type:   'application/json'
		annotations: mcp.Annotations{
			audience: ['user', 'assistant']
			priority: 0.9
		}
	}, fn [roots] (_ mcp.Context, uri string) !mcp.ReadResourceResult {
		return mcp.ReadResourceResult{
			contents: [
				mcp.ResourceContents{
					uri:       uri
					mime_type: 'application/json'
					text:      ecosystem_matrix_json(roots)
				},
			]
		}
	})!

	srv.add_resource(mcp.Resource{
		uri:         'vlang-science://adrs/index'
		name:        'adrs-index'
		title:       'Vlang Science ADR Index'
		description: 'Accepted Architecture Decision Records governing ecosystem DAG, safety, and isolation.'
		mime_type:   'application/json'
		annotations: mcp.Annotations{
			audience: ['user', 'assistant']
			priority: 0.8
		}
	}, fn (_ mcp.Context, uri string) !mcp.ReadResourceResult {
		return mcp.ReadResourceResult{
			contents: [
				mcp.ResourceContents{
					uri:       uri
					mime_type: 'application/json'
					text:      adrs_index_json()
				},
			]
		}
	})!

	srv.add_resource(mcp.Resource{
		uri:         'vlang-science://backends/maturity'
		name:        'backends-maturity'
		title:       'Compute & Cryptography Maturity Disclosure'
		description: 'Truthful disclosure of CPU verification, hardware-unverified GPU backends, and VPQC expert-review gate.'
		mime_type:   'application/json'
		annotations: mcp.Annotations{
			audience: ['user', 'assistant']
			priority: 0.95
		}
	}, fn (_ mcp.Context, uri string) !mcp.ReadResourceResult {
		return mcp.ReadResourceResult{
			contents: [
				mcp.ResourceContents{
					uri:       uri
					mime_type: 'application/json'
					text:      backends_maturity_json()
				},
			]
		}
	})!

	srv.add_resource_template_handler(mcp.ResourceTemplate{
		uri_template: 'vlang-science://module/{name}'
		name:         'module-info'
		title:        'Vlang Science Module Info'
		description:  'Version and maturity lookup template for a Vlang Science module.'
		mime_type:    'application/json'
	}, fn [roots] (_ mcp.Context, uri string) !mcp.ReadResourceResult {
		mod_name := uri.all_after('vlang-science://module/').trim_space()
		for m in discover_installed_modules(roots) {
			if m.repo == mod_name || m.vmod_name == mod_name {
				return mcp.ReadResourceResult{
					contents: [
						mcp.ResourceContents{
							uri:       uri
							mime_type: 'application/json'
							text:      json.encode({
								'repo':             json.Any(m.repo)
								'vmod_name':        json.Any(m.vmod_name)
								'version':          json.Any(m.version)
								'installed':        json.Any(m.installed)
								'compute_maturity': json.Any(m.compute_maturity)
								'security_gate':    json.Any(m.security_gate)
							})
						},
					]
				}
			}
		}
		return error('resources: unknown vlang-science module `${mod_name}`')
	})!
}

// register_default_prompts registers safe, bounded workflow planning prompts on `srv`.
pub fn register_default_prompts(mut srv mcp.Server) ! {
	srv.add_prompt(mcp.Prompt{
		name:        'science-workflow-plan'
		title:       'Vlang Science Workflow Planner'
		description: 'Structures a safe, bounded scientific computation plan using Science MCP tools.'
		arguments:   [
			mcp.PromptArgument{
				name:        'task'
				description: 'Scientific computation objective'
				required:    true
			},
			mcp.PromptArgument{
				name:        'domain'
				description: 'Target Vlang Science domain (vsl, vtl, vdl, vql, vpqc, llama, langchainv, vsciml, vsim, studio)'
				required:    false
			},
		]
	}, fn (_ mcp.Context, arguments string) !mcp.GetPromptResult {
		parsed := json.decode[json.Any](if arguments.trim_space() == '' {
			'{}'
		} else {
			arguments
		}) or { json.Any(map[string]json.Any{}) }
		task := (parsed.as_map()['task'] or { json.Any('scientific analysis') }).str()
		domain := (parsed.as_map()['domain'] or { json.Any('all') }).str()
		return mcp.GetPromptResult{
			description: 'Bounded Science MCP execution plan'
			messages:    [
				mcp.prompt_text_message('user', 'Plan a bounded Vlang Science MCP workflow for domain `${domain}` and task: ${task}. Inspect vlang-science://ecosystem/matrix first, respect tool dimension limits (N<=256 linear solve, n_qubits<=14 statevector / <=8 density matrix / <=100 Clifford), enforce simulation_only=true for VSim, never export VPQC secrets, and never assume hardware-unverified GPU backends.'),
			]
		}
	})!

	srv.add_prompt(mcp.Prompt{
		name:        'pqc-migration-plan'
		title:       'NIST IR 8547 PQC Migration Plan'
		description: 'Builds a read-only post-quantum migration inventory and rollout plan using VPQC tools.'
		arguments:   [
			mcp.PromptArgument{
				name:        'standard'
				description: 'Target PQC standard (fips-203, fips-204, fips-205, nist-ir-8547, x25519-mlkem768)'
				required:    false
			},
		]
	}, fn (_ mcp.Context, arguments string) !mcp.GetPromptResult {
		parsed := json.decode[json.Any](if arguments.trim_space() == '' {
			'{}'
		} else {
			arguments
		}) or { json.Any(map[string]json.Any{}) }
		standard := (parsed.as_map()['standard'] or { json.Any('nist-ir-8547') }).str()
		return mcp.GetPromptResult{
			description: 'Zero-secret post-quantum migration assessment plan'
			messages:    [
				mcp.prompt_text_message('user', 'Run vpqc_audit_migration and vpqc_params_selftest targeting ${standard}. Summarize quantum-vulnerable primitives, hybrid transition sizes, and preserve the zero-private-key-export invariant.'),
			]
		}
	})!
}

fn filter_completions(candidates []string, prefix string) mcp.CompletionResult {
	needle := prefix.trim_space().to_lower()
	mut matches := []string{}
	for item in candidates {
		if needle == '' || item.to_lower().starts_with(needle) {
			matches << item
		}
	}
	return mcp.CompletionResult{
		values:   matches
		total:    matches.len
		has_more: false
	}
}

// register_default_completions registers `completion/complete` handlers for prompt and resource template arguments.
pub fn register_default_completions(mut srv mcp.Server) ! {
	domains := ['vsl', 'vtl', 'vdl', 'vql', 'vpqc', 'llama', 'langchainv', 'vsciml', 'vsim', 'studio']
	srv.add_completion(mcp.CompletionRef{
		ref_type: 'ref/prompt'
		name:     'science-workflow-plan'
	}, 'domain', fn [domains] (_ mcp.Context, current_value string, _ string) !mcp.CompletionResult {
		return filter_completions(domains, current_value)
	})!

	tasks := [
		'linear-system-solve',
		'fft-spectral-analysis',
		'tensor-svd-gradcheck',
		'dataframe-sketch-profile',
		'qec-steane-decoding',
		'pqc-migration-audit',
		'gguf-memory-budget',
		'pinn-heat-pde',
		'cartpole-safety-envelope',
		'studio-dag-validation',
	]
	srv.add_completion(mcp.CompletionRef{
		ref_type: 'ref/prompt'
		name:     'science-workflow-plan'
	}, 'task', fn [tasks] (_ mcp.Context, current_value string, _ string) !mcp.CompletionResult {
		return filter_completions(tasks, current_value)
	})!

	pqc_standards := ['fips-203', 'fips-204', 'fips-205', 'nist-ir-8547', 'x25519-mlkem768']
	srv.add_completion(mcp.CompletionRef{
		ref_type: 'ref/prompt'
		name:     'pqc-migration-plan'
	}, 'standard', fn [pqc_standards] (_ mcp.Context, current_value string, _ string) !mcp.CompletionResult {
		return filter_completions(pqc_standards, current_value)
	})!

	mod_names := ['vsl', 'vtl', 'vdl', 'vql', 'vpqc', 'llama.v', 'langchainv', 'vsciml', 'vsim',
		'studio', 'science-mcp']
	srv.add_completion(mcp.CompletionRef{
		ref_type: 'ref/resource'
		uri:      'vlang-science://module/{name}'
	}, 'name', fn [mod_names] (_ mcp.Context, current_value string, _ string) !mcp.CompletionResult {
		return filter_completions(mod_names, current_value)
	})!
}
