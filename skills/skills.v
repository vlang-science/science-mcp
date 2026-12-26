module skills

import crypto.sha256
import json2 as json
import mcp

// SkillSpec describes a version-aware reusable agent skill exposed over MCP.
pub struct SkillSpec {
pub:
	id          string
	name        string
	description string
	version     string
	markdown    string
}

// default_skill_specs returns the built-in version-aware Vlang Science agent skills across all 10 domains.
pub fn default_skill_specs() []SkillSpec {
	return [
		SkillSpec{
			id:          'vlang-science-ecosystem'
			name:        'vlang-science-ecosystem'
			description: 'Acyclic Vlang Science stack overview across all 10 domains (vsl, vtl, vdl, vql, vpqc, llama.v, langchainv, vsciml, vsim, studio), MCP Apps ui:// views, async Tasks, and workstation-safe verification.'
			version:     '0.2.0'
			markdown:    '---\nname: vlang-science-ecosystem\ndescription: Acyclic Vlang Science stack overview across all 10 domains, MCP Apps, Tasks, and safety rules.\n---\n\n# Vlang Science Ecosystem Skill (`science-mcp v0.2.0`)\n\n## Package Graph & Versions\n- `vsl` (`v0.2.0-beta.7`): BLAS/LAPACK, dense/sparse linear algebra, ODEs, stats, FFT, roots, quadrature, classical ML.\n- `vtl` (`v0.2.0-beta.7`): N-dimensional `Tensor[T]`, SVD/covariance, autograd gradcheck, neural layer analysis.\n- `vdl` (`v0.1.0`): Typed columnar `Series`, `DataFrame`, CSV/JSONL/Parquet, lazy query plans, `x.sketches` HLL/SpaceSaving.\n- `vql` (`v0.3.0`): Pure-V quantum circuits, statevector/density-matrix/stabilizer simulation, QASM 3, QEC, QIS, VQE/QAOA.\n- `vpqc` (`v0.4.0`): Isolated post-quantum cryptography (`dependencies: []`, zero private-key export, NIST IR 8547 migration audit).\n- `llama.v`: Pure-V GGUF v2/v3 inspection and quantization/KV-cache memory budget planning.\n- `langchainv` (`v0.2.0`): Prompt templates with `x.secret` redaction, `x.lsh` deduplication, eval grading, OTLP traces.\n- `vsciml` (`v0.1.0`): Poisson/Heat PINNs, Neural ODEs, SINDy sparse discovery, Bayesian Laplace UQ.\n- `vsim` (`v0.1.0`): CartPole, DoublePendulum, Planar2LinkArm, PID/MPC, RL (`simulation_only: true` unconditionally).\n- `studio`: Reactive `.vnb.json`/`.ipynb` notebook validation, DAG pipeline compilation, 10-domain catalog, embedded `ui://vlang-science/*` MCP Apps.\n\n## Safety & Verification Rules\n- Invoke `v` with `VJOBS=1 -no-parallel -cc gcc` under `flock` + `systemd-run` memory/CPU bounds.\n- Never assume CUDA/Vulkan/OpenCL backends are hardware-verified; default CPU execution is the verified reference tier.\n- Zero arbitrary shell or code execution tools exist in `science-mcp` (`ADR-008`).\n'
		},
		SkillSpec{
			id:          'vsl-vtl-numerical'
			name:        'vsl-vtl-numerical'
			description: 'Using bounded vsl linear solvers, RK45 ODE, FFT spectra, statistical inference, roots/quadrature, classical ML, and vtl tensor/autograd/FLOP tools.'
			version:     '0.2.0'
			markdown:    '---\nname: vsl-vtl-numerical\ndescription: Bounded VSL numerical computing and VTL tensor, autograd, and layer FLOP analysis.\n---\n\n# VSL & VTL Numerical Skill (`vsl v0.2.0-beta.7`, `vtl v0.2.0-beta.7`)\n\n## Bounded MCP Tools\n- `vsl_solve_linear`: Dense `A*x = b` via `vsl.la.den_solve` (`1 <= N <= 256`).\n- `vsl_ode_rk45`: Adaptive Dormand-Prince RK45 IVP solver (`max_steps <= 5000`).\n- `vsl_fft_spectrum`: 1D complex FFT power spectrum and Parseval energy check via `vsl.fft`.\n- `vsl_stats_inference`: Summary statistics, confidence interval, one-sample t-test, MAD, correlation, and linear fit.\n- `vsl_roots_integrate`: Bounded bisection/secant root finding and Simpson/trapezoidal quadrature.\n- `vsl_ml_analyze`: Classical PCA (`vsl.ml.new_pca`) and K-Means (`vsl.ml.Kmeans.from_matrix`) clustering.\n- `vtl_tensor_stats`: Matrix SVD, covariance/correlation, and matmul via `vtl.la`.\n- `vtl_autograd_check`: Analytical vs finite-difference verification via `vtl.autograd.grad_check`.\n- `vtl_layer_analyzer`: Shape, parameter, memory, and FLOP estimator for neural architectures.\n'
		},
		SkillSpec{
			id:          'vdl-data-sketches'
			name:        'vdl-data-sketches'
			description: 'Workspace-confined VDL CSV/JSONL/Parquet inspection, LazyFrame filter/groupby/explain plans, and HyperLogLog/SpaceSaving streaming sketches.'
			version:     '0.2.0'
			markdown:    '---\nname: vdl-data-sketches\ndescription: Workspace-confined VDL tabular analytics, LazyFrame plans, and streaming sketches.\n---\n\n# VDL DataFrame & Sketches Skill (`vdl v0.1.0`)\n\n## Bounded MCP Tools\n- `vdl_query_summary`: Read-only CSV, JSONL, and Parquet schema + column summary inside `workspace_root`.\n- `vdl_filter_aggregate`: LazyFrame `filter`, `group_by_agg`, and `explain()` plan inspection via `vdl.lazy`.\n- `vdl_profile_sketches`: Approximate cardinality (`x.sketches.HyperLogLog`), heavy hitters (`x.sketches.SpaceSaving`), and frequency estimates (`x.sketches.CountMin`).\n\n## Security\n- All file paths pass `validate_workspace_path`, rejecting `..`, absolute paths, URL-encoded traversals, and symlink escapes.\n'
		},
		SkillSpec{
			id:          'vql-vpqc-quantum-crypto'
			name:        'vql-vpqc-quantum-crypto'
			description: 'Quantum simulation bounds in vql (statevector <= 14, density matrix <= 8, Clifford <= 100), QASM 3, QEC decoders, VQE/QAOA, and zero-secret vpqc auditing.'
			version:     '0.2.0'
			markdown:    '---\nname: vql-vpqc-quantum-crypto\ndescription: Bounded VQL quantum simulation/QEC/VQE and zero-secret VPQC FIPS 203/204/205 auditing.\n---\n\n# VQL & VPQC Skill (`vql v0.3.0`, `vpqc v0.4.0`)\n\n## Quantum Tools\n- `vql_simulate_circuit`: Statevector (`<= 14q`), density matrix with Kraus noise (`<= 8q`), and Clifford stabilizer (`<= 100q`).\n- `vql_qasm3_analyze`: Parses OpenQASM 3 programs via `vql.core.parse_qasm3_program` and reports depth/Clifford status.\n- `vql_qec_decode`: Stabilizer codes (`bit_flip_3`, `phase_flip_3`, `steane_7_1_3`) with MWPM or Union-Find decoding.\n- `vql_variational_qis`: Fidelity, purity, entanglement entropy, H2 VQE, and MaxCut QAOA expectation.\n\n## Post-Quantum Cryptography (`vpqc`)\n- `vpqc_params_selftest`: Ephemeral FIPS 203 ML-KEM, FIPS 204 ML-DSA, FIPS 205 SLH-DSA, and X25519+ML-KEM-768 hybrid self-test with `x.secret` wrapping and `crypto.subtle.secure_zero` + `.zeroize()` wiping (ZERO private-key export).\n- `vpqc_audit_migration`: Read-only NIST IR 8547 migration readiness auditor for algorithms, OIDs, source text, `v.mod`, X.509 PEM, and workspace directories.\n'
		},
		SkillSpec{
			id:          'llama-gguf-local-llm'
			name:        'llama-gguf-local-llm'
			description: 'Pure-V GGUF v2/v3 header and tensor quantization inspection plus LLM weights and GQA KV-cache memory budgeting.'
			version:     '0.2.0'
			markdown:    '---\nname: llama-gguf-local-llm\ndescription: Safe bounded GGUF inspection and quantization/KV-cache memory budgeting.\n---\n\n# llama.v & GGUF Skill (`science-mcp v0.2.0`)\n\n## Tools\n- `llama_inspect_gguf`: Pure-V bounded GGUF v2/v3 header, metadata KV, and tensor quantization inspector inside `workspace_root` (never loads full multi-GB model weights).\n- `llama_memory_budget`: Estimates weights, GQA KV-cache, and activation memory across `f16`, `bf16`, `q8_0`, `q6_k`, `q5_k`, `q4_k_m`, `q4_0`, `q3_k`, `q2_k`.\n'
		},
		SkillSpec{
			id:          'langchainv-agents-evals'
			name:        'langchainv-agents-evals'
			description: 'Deterministic prompt rendering with x.secret redaction, x.lsh MinHash/SimHash deduplication, eval suite grading, and OTLP trace aggregation.'
			version:     '0.2.0'
			markdown:    '---\nname: langchainv-agents-evals\ndescription: Deterministic LangChainV prompts, LSH deduplication, evals, and redacted OTLP telemetry.\n---\n\n# LangChainV Skill (`langchainv v0.2.0`)\n\n## Tools\n- `langchainv_render_prompt`: Validates variables and formats `StringTemplate` prompts while redacting secret-like variables via `x.secret.new`.\n- `langchainv_dedup_similarity`: Computes pairwise SimHash and MinHash Jaccard similarity using `vlib/x/lsh`.\n- `langchainv_eval_trace`: Grades exact match, tool trajectories, and latency/token budgets via `langchainv.evals` and summarizes OTLP spans via `langchainv.telemetry`.\n'
		},
		SkillSpec{
			id:          'vsciml-vsim-bounded-tools'
			name:        'vsciml-vsim-bounded-tools'
			description: 'Bounded 1D Poisson/Heat PINNs, Neural ODE adjoints, SINDy discovery, Laplace UQ, and simulation-only VSim robotics/MPC/RL.'
			version:     '0.2.0'
			markdown:    '---\nname: vsciml-vsim-bounded-tools\ndescription: Bounded VSciML PDE/ODE/SINDy/UQ solvers and VSim simulation-only robotics/RL.\n---\n\n# VSciML & VSim Bounded Tools Skill (`vsciml v0.1.0`, `vsim v0.1.0`)\n\n## Tools\n- `vsciml_pinn_1d`: Bounded 1D Poisson PINN solver (`epochs <= 500`, MCP Tasks optional).\n- `vsciml_heat_neural_ode`: 1D Heat PINN (`solve_heat_1d`) and Neural ODE forward/adjoint gradient analysis.\n- `vsciml_sindy_uq`: SINDy STLSQ equation discovery and Bayesian Laplace 1D uncertainty quantification.\n- `vsim_step_sim`: Closed-loop CartPole + PID simulation under `SafetyInterlock` (`simulation_only: true`).\n- `vsim_robotics_rl`: DoublePendulum, Planar2LinkArm, MPC, bounded CartPole REINFORCE/Q-Learning, and envelope verification.\n\n## Safety Invariant\n- Physical hardware actuation is unconditionally disabled in `science-mcp` (`ADR-008`).\n'
		},
		SkillSpec{
			id:          'studio-workbench-bridge'
			name:        'studio-workbench-bridge'
			description: 'Vlang Science Studio .vnb.json/.ipynb notebook inspection, visual pipeline DAG validation, 10-domain starter catalog, and embedded ui:// MCP Apps.'
			version:     '0.2.0'
			markdown:    '---\nname: studio-workbench-bridge\ndescription: Vlang Science Studio notebook/DAG bridge and WCAG 2.2 AA MCP Apps integration.\n---\n\n# Studio Workbench Bridge Skill (`science-mcp v0.2.0`)\n\n## Tools\n- `studio_notebook_inspect`: Validates `.vnb.json` and `.ipynb` schemas, DAG acyclicity, topological order, and cell summaries.\n- `studio_pipeline_validate`: Validates visual pipeline DAGs, checks typed node-to-tool mappings, and emits topological execution stages.\n- `studio_template_catalog`: Lists starter notebook and pipeline templates across all 10 Vlang Science domains.\n\n## In-Process Mounting\n- Studio mounts `ScienceMCPServer.http_handler()` on loopback `127.0.0.1` and renders the 10 embedded `ui://vlang-science/*` MCP Apps with strict `UiCsp`.\n'
		},
	]
}

// skill_uri returns the canonical MCP skill URI for a `SkillSpec`.
pub fn skill_uri(spec SkillSpec) string {
	return 'skill://vlang-science/${spec.name}/SKILL.md'
}

// register_default_skills registers all built-in version-aware agent skills on `srv`.
pub fn register_default_skills(mut srv mcp.Server) ! {
	specs := default_skill_specs()
	mut by_uri := map[string]SkillSpec{}
	for spec in specs {
		uri := skill_uri(spec)
		by_uri[uri] = spec
		digest := 'sha256:${sha256.hexhash(spec.markdown)}'
		frontmatter := json.encode({
			'name':        spec.name
			'description': spec.description
			'version':     spec.version
		})
		resources := json.encode([
			mcp.SkillResource{
				uri:    uri
				digest: digest
				size:   spec.markdown.len
			},
		])
		srv.add_skill(mcp.Skill{
			uri:         uri
			frontmatter: frontmatter
			resources:   resources
		}, fn [by_uri] (_ mcp.Context, req_uri string) !mcp.ReadResourceResult {
			matched := by_uri[req_uri] or {
				return error('skills: unknown skill resource `${req_uri}`')
			}
			return mcp.ReadResourceResult{
				contents: [
					mcp.ResourceContents{
						uri:       req_uri
						mime_type: 'text/markdown'
						text:      matched.markdown
					},
				]
			}
		})!
	}
}
