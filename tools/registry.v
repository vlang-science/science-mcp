module tools

import context
import json2 as json
import langchainv.tools as lc_tools
import mcp

// BoundedToolDescriptor pairs an `mcp.Tool` schema definition with its bounded execution handler.
pub struct BoundedToolDescriptor {
pub:
	tool    mcp.Tool
	handler fn (string, ToolPolicy) !string @[required]
}

fn make_tool(name string, title string, description string, input_schema string, ui_uri string, task_support string, idempotent bool) mcp.Tool {
	mut t := mcp.Tool{
		name:         name
		title:        title
		description:  description
		input_schema: input_schema
		execution:    if task_support != '' {
			mcp.ToolExecution{
				task_support: task_support
			}
		} else {
			mcp.ToolExecution{}
		}
		annotations:  mcp.ToolAnnotations{
			title:            title
			read_only_hint:   true
			destructive_hint: false
			idempotent_hint:  idempotent
			open_world_hint:  false
		}
	}
	if ui_uri != '' {
		t.attach_ui_meta(mcp.new_ui_tool_meta(ui_uri))
	}
	return t
}

// default_tool_names returns the canonical list of all 32 bounded Science MCP tool names.
pub fn default_tool_names() []string {
	return [
		'vsl_solve_linear',
		'vsl_ode_rk45',
		'vsl_fft_spectrum',
		'vsl_stats_inference',
		'vsl_roots_integrate',
		'vsl_ml_analyze',
		'vtl_tensor_stats',
		'vtl_autograd_check',
		'vtl_layer_analyzer',
		'vdl_query_summary',
		'vdl_filter_aggregate',
		'vdl_profile_sketches',
		'vql_simulate_circuit',
		'vql_qasm3_analyze',
		'vql_qec_decode',
		'vql_variational_qis',
		'vpqc_params_selftest',
		'vpqc_audit_migration',
		'llama_inspect_gguf',
		'llama_memory_budget',
		'langchainv_render_prompt',
		'langchainv_dedup_similarity',
		'langchainv_eval_trace',
		'vsciml_pinn_1d',
		'vsciml_heat_neural_ode',
		'vsciml_sindy_uq',
		'vsim_step_sim',
		'vsim_robotics_rl',
		'studio_notebook_inspect',
		'studio_pipeline_validate',
		'studio_template_catalog',
		'ecosystem_version_check',
	]
}

// default_tool_descriptors returns all 32 bounded, typed Science MCP tools across all 10 domains + Studio (zero arbitrary-exec tools).
pub fn default_tool_descriptors(policy ToolPolicy) []BoundedToolDescriptor {
	return [
		// --- VSL (6 tools) ---
		BoundedToolDescriptor{
			tool:    make_tool('vsl_solve_linear', 'Solve Dense Linear System (VSL)',
				'Solves bounded dense A*x = b via vsl.la.den_solve (dimension N in 1..${policy.max_matrix_dim}).',
				'{"type":"object","additionalProperties":false,"required":["a","b"],"properties":{"a":{"type":"array","minItems":1,"maxItems":${policy.max_matrix_dim},"items":{"type":"array","items":{"type":"number"}}},"b":{"type":"array","minItems":1,"maxItems":${policy.max_matrix_dim},"items":{"type":"number"}}}}',
				'ui://vlang-science/vsl', '', true)
			handler: run_vsl_solve_linear
		},
		BoundedToolDescriptor{
			tool:    make_tool('vsl_ode_rk45', 'Adaptive ODE RK45 Integrator (VSL)',
				'Integrates bounded ODE IVPs (harmonic, damped, exponential) via vsl.ode.solve_rk45 (max_steps <= ${policy.max_ode_steps}).',
				'{"type":"object","additionalProperties":false,"required":["system","y0","t_end"],"properties":{"system":{"type":"string","enum":["harmonic","damped","exponential"]},"y0":{"type":"array","minItems":1,"maxItems":8,"items":{"type":"number"}},"t_start":{"type":"number"},"t_end":{"type":"number"},"params":{"type":"array","maxItems":8,"items":{"type":"number"}},"max_steps":{"type":"integer","minimum":1,"maximum":${policy.max_ode_steps}}}}',
				'ui://vlang-science/vsl', '', true)
			handler: run_vsl_ode_rk45
		},
		BoundedToolDescriptor{
			tool:    make_tool('vsl_fft_spectrum', '1D FFT Spectral Analysis (VSL)',
				'Computes bounded 1D complex FFT spectrum, dominant frequency, and Parseval energy via vsl.fft (len <= ${policy.max_fft_len}).',
				'{"type":"object","additionalProperties":false,"required":["signal"],"properties":{"signal":{"type":"array","minItems":2,"maxItems":${policy.max_fft_len},"items":{"type":"number"}},"sample_rate":{"type":"number"},"top_k":{"type":"integer","minimum":1,"maximum":64}}}',
				'ui://vlang-science/vsl', '', true)
			handler: run_vsl_fft_spectrum
		},
		BoundedToolDescriptor{
			tool:    make_tool('vsl_stats_inference', 'Descriptive Statistics & Inference (VSL)',
				'Computes descriptive stats, MAD, confidence interval, one-sample t-test, correlation, and linear fit via vsl.stats and vsl.fit.',
				'{"type":"object","additionalProperties":false,"required":["x"],"properties":{"x":{"type":"array","minItems":2,"maxItems":${policy.max_stats_len},"items":{"type":"number"}},"y":{"type":"array","minItems":2,"maxItems":${policy.max_stats_len},"items":{"type":"number"}},"mu0":{"type":"number"},"confidence":{"type":"number"},"ddof":{"type":"integer","minimum":0}}}',
				'ui://vlang-science/vsl', '', true)
			handler: run_vsl_stats_inference
		},
		BoundedToolDescriptor{
			tool:    make_tool('vsl_roots_integrate', 'Root Finding & Quadrature (VSL)',
				'Runs bounded bisection/secant root finding (vsl.roots) and Simpson/trapezoidal quadrature (vsl.integrate) on built-in analytic families.',
				'{"type":"object","additionalProperties":false,"properties":{"operation":{"type":"string","enum":["root_bisection","root_secant","integrate_simpson","integrate_trapezoidal"]},"family":{"type":"string","enum":["polynomial","trig_shifted","exp_decay"]},"coeffs":{"type":"array","minItems":1,"maxItems":16,"items":{"type":"number"}},"a":{"type":"number"},"b":{"type":"number"},"tol":{"type":"number"},"max_iter":{"type":"integer","minimum":1,"maximum":2000},"n_subintervals":{"type":"integer","minimum":2,"maximum":4000}}}',
				'ui://vlang-science/vsl', '', true)
			handler: run_vsl_roots_integrate
		},
		BoundedToolDescriptor{
			tool:    make_tool('vsl_ml_analyze', 'Classical ML PCA & K-Means (VSL)',
				'Runs bounded Principal Component Analysis (vsl.ml.PCA) or K-Means++ clustering (vsl.ml.Kmeans) on tabular feature matrices.',
				'{"type":"object","additionalProperties":false,"required":["data"],"properties":{"algorithm":{"type":"string","enum":["pca","kmeans"]},"data":{"type":"array","minItems":2,"maxItems":256,"items":{"type":"array","items":{"type":"number"}}},"n_components":{"type":"integer","minimum":1,"maximum":32},"k":{"type":"integer","minimum":1,"maximum":16},"epochs":{"type":"integer","minimum":1,"maximum":500},"seed":{"type":"integer","minimum":0}}}',
				'ui://vlang-science/vsl', '', true)
			handler: run_vsl_ml_analyze
		},
		// --- VTL (3 tools) ---
		BoundedToolDescriptor{
			tool:    make_tool('vtl_tensor_stats', 'Tensor SVD, Covariance & Matmul (VTL)',
				'Computes bounded tensor SVD, covariance/correlation matrices, or matrix multiplication via vtl and vtl.la.',
				'{"type":"object","additionalProperties":false,"required":["matrix"],"properties":{"operation":{"type":"string","enum":["svd","covariance","correlation","matmul"]},"matrix":{"type":"array","minItems":1,"maxItems":64,"items":{"type":"array","items":{"type":"number"}}},"rhs":{"type":"array","minItems":1,"maxItems":64,"items":{"type":"array","items":{"type":"number"}}}}}',
				'ui://vlang-science/vtl', '', true)
			handler: run_vtl_tensor_stats
		},
		BoundedToolDescriptor{
			tool:    make_tool('vtl_autograd_check', 'Autograd Forward-Backward Check (VTL)',
				'Verifies analytical backpropagation gradients against central finite differences via vtl.autograd.grad_check.',
				'{"type":"object","additionalProperties":false,"required":["values"],"properties":{"expression":{"type":"string","enum":["quadratic","cubic_sum","weighted_squares"]},"values":{"type":"array","minItems":1,"maxItems":32,"items":{"type":"number"}},"eps":{"type":"number"},"tolerance":{"type":"number"}}}',
				'ui://vlang-science/vtl', '', true)
			handler: run_vtl_autograd_check
		},
		BoundedToolDescriptor{
			tool:    make_tool('vtl_layer_analyzer', 'Neural Layer Shape & FLOP Analyzer (VTL)',
				'Estimates output shapes, parameter counts, dtype memory, and FLOPs for Linear, Conv2D, and Attention stacks.',
				'{"type":"object","additionalProperties":false,"required":["layers"],"properties":{"layers":{"type":"array","minItems":1,"maxItems":64,"items":{"type":"object"}},"batch_size":{"type":"integer","minimum":1,"maximum":1024},"dtype":{"type":"string","enum":["f64","f32","f16","bf16","q8_0","q4_k_m"]}}}',
				'ui://vlang-science/vtl', '', true)
			handler: run_vtl_layer_analyzer
		},
		// --- VDL (3 tools) ---
		BoundedToolDescriptor{
			tool:    make_tool('vdl_query_summary', 'Read-Only Dataset Summary (VDL)',
				'Reads CSV, JSONL, or Parquet files strictly inside workspace_root and returns schema & summary statistics (path-traversal protected).',
				'{"type":"object","additionalProperties":false,"required":["path"],"properties":{"path":{"type":"string","minLength":1},"format":{"type":"string","enum":["auto","csv","jsonl","parquet"]},"limit_rows":{"type":"integer","minimum":1,"maximum":${policy.max_query_rows}}}}',
				'ui://vlang-science/vdl', '', true)
			handler: run_vdl_query_summary
		},
		BoundedToolDescriptor{
			tool:    make_tool('vdl_filter_aggregate', 'LazyFrame Filter & GroupBy (VDL)',
				'Runs workspace-confined vdl.lazy filter, group_by_agg, and explain() query plan inspection on CSV, JSONL, or Parquet files.',
				'{"type":"object","additionalProperties":false,"required":["path"],"properties":{"path":{"type":"string","minLength":1},"format":{"type":"string","enum":["auto","csv","jsonl","parquet"]},"filter_column":{"type":"string"},"filter_op":{"type":"string","enum":["eq","ne","lt","le","gt","ge"]},"filter_value":{},"group_by":{"type":"array","items":{"type":"string"}},"agg_column":{"type":"string"},"agg_op":{"type":"string","enum":["sum","mean","min","max","count","median","std"]},"limit":{"type":"integer","minimum":1,"maximum":1000}}}',
				'ui://vlang-science/vdl', '', true)
			handler: run_vdl_filter_aggregate
		},
		BoundedToolDescriptor{
			tool:    make_tool('vdl_profile_sketches', 'Streaming HyperLogLog & Top-K Sketches (VDL)',
				'Computes approx_nunique (x.sketches.HyperLogLog) and approx_top_k (SpaceSaving + CountMin) on inline arrays or workspace dataset columns.',
				'{"type":"object","additionalProperties":false,"properties":{"values":{"type":"array","minItems":1,"maxItems":${policy.max_query_rows},"items":{"type":"string"}},"path":{"type":"string"},"column":{"type":"string"},"format":{"type":"string","enum":["auto","csv","jsonl","parquet"]},"top_k":{"type":"integer","minimum":1,"maximum":64},"hll_precision":{"type":"integer","minimum":4,"maximum":14}}}',
				'ui://vlang-science/vdl', '', true)
			handler: run_vdl_profile_sketches
		},
		// --- VQL (4 tools) ---
		BoundedToolDescriptor{
			tool:    make_tool('vql_simulate_circuit', 'Bounded Quantum Circuit Simulator (VQL)',
				'Simulates quantum circuits via vql.sim (statevector <= ${policy.max_statevector_qubits}q, density_matrix <= ${policy.max_density_qubits}q with Kraus noise, Clifford stabilizer <= ${policy.max_stabilizer_qubits}q).',
				'{"type":"object","additionalProperties":false,"required":["n_qubits"],"properties":{"backend":{"type":"string","enum":["statevector","density_matrix","stabilizer"]},"n_qubits":{"type":"integer","minimum":1,"maximum":${policy.max_stabilizer_qubits}},"preset":{"type":"string","enum":["bell","ghz"]},"gates":{"type":"array","maxItems":${policy.max_circuit_gates},"items":{"type":"object","required":["op","targets"],"properties":{"op":{"type":"string"},"targets":{"type":"array","items":{"type":"integer"}}}}},"shots":{"type":"integer","minimum":0,"maximum":${policy.max_shots}},"seed":{"type":"integer","minimum":0},"noise_channel":{"type":"string","enum":["none","depolarizing","bit_flip","phase_flip","amplitude_damping"]},"noise_prob":{"type":"number"}}}',
				'ui://vlang-science/vql', 'optional', true)
			handler: run_vql_simulate_circuit
		},
		BoundedToolDescriptor{
			tool:    make_tool('vql_qasm3_analyze', 'OpenQASM 3 Circuit Analyzer (VQL)',
				'Parses and statically unrolls OpenQASM 3 programs via vql.core.parse_qasm3_program, reporting gate histogram and Clifford-only status.',
				'{"type":"object","additionalProperties":false,"required":["qasm"],"properties":{"qasm":{"type":"string","minLength":1,"maxLength":65536}}}',
				'ui://vlang-science/vql', '', true)
			handler: run_vql_qasm3_analyze
		},
		BoundedToolDescriptor{
			tool:    make_tool('vql_qec_decode', 'QEC Stabilizer Decoder Explorer (VQL)',
				'Builds DetectorErrorModels for bit_flip_3, phase_flip_3, surface_distance_3, or steane_7_1_3 and evaluates MWPM, Union-Find, or syndrome lookup decoders.',
				'{"type":"object","additionalProperties":false,"properties":{"code":{"type":"string","enum":["bit_flip_3","phase_flip_3","surface_distance_3","steane_7_1_3"]},"decoder":{"type":"string","enum":["mwpm","union_find","syndrome"]},"p_x":{"type":"number"},"p_z":{"type":"number"},"shots":{"type":"integer","minimum":1,"maximum":${policy.max_qec_shots}},"seed":{"type":"integer","minimum":0}}}',
				'ui://vlang-science/vql', 'optional', true)
			handler: run_vql_qec_decode
		},
		BoundedToolDescriptor{
			tool:    make_tool('vql_variational_qis', 'VQE, QAOA & QIS Metrics (VQL)',
				'Evaluates bounded H2 VQE optimization, MaxCut QAOA expectation, or GHZ entanglement entropy/purity/fidelity via vql.algo and vql.qis.',
				'{"type":"object","additionalProperties":false,"properties":{"mode":{"type":"string","enum":["vqe_h2","qaoa_maxcut","entanglement_ghz"]},"bond_distance":{"type":"number"},"max_iters":{"type":"integer","minimum":1,"maximum":100},"num_nodes":{"type":"integer","minimum":2,"maximum":8},"edges":{"type":"array"},"gammas":{"type":"array","items":{"type":"number"}},"betas":{"type":"array","items":{"type":"number"}},"n_qubits":{"type":"integer","minimum":2,"maximum":8}}}',
				'ui://vlang-science/vql', 'optional', true)
			handler: run_vql_variational_qis
		},
		// --- VPQC (2 tools) ---
		BoundedToolDescriptor{
			tool:    make_tool('vpqc_params_selftest', 'NIST PQC Parameter & Zero-Secret Self-Test (VPQC)',
				'Inspects FIPS 203 ML-KEM, FIPS 204 ML-DSA, FIPS 205 SLH-DSA, and X25519+ML-KEM-768 sizes/latency with immediate secret zeroization (zero private-key export).',
				'{"type":"object","additionalProperties":false,"properties":{"scheme":{"type":"string","enum":["ml-kem-512","ml-kem-768","ml-kem-1024","ml-dsa-44","ml-dsa-65","ml-dsa-87","slh-dsa-sha2-128f","slh-dsa-shake-128f","x25519-mlkem768"]},"run_selftest":{"type":"boolean"}}}',
				'ui://vlang-science/vpqc', '', false)
			handler: run_vpqc_params_selftest
		},
		BoundedToolDescriptor{
			tool:    make_tool('vpqc_audit_migration', 'NIST IR 8547 PQC Migration Auditor (VPQC)',
				'Read-only post-quantum readiness auditor classifying algorithms, OIDs, source text, v.mod, X.509 PEM certificates, or workspace directories.',
				'{"type":"object","additionalProperties":false,"properties":{"mode":{"type":"string","enum":["algorithm","oid","source_text","vmod","x509_pem","directory"]},"algorithm":{"type":"string"},"oid":{"type":"string"},"text":{"type":"string"},"path":{"type":"string"},"max_files":{"type":"integer","minimum":1,"maximum":${policy.max_audit_files}}}}',
				'ui://vlang-science/vpqc', '', true)
			handler: run_vpqc_audit_migration
		},
		// --- llama.v / GGUF (2 tools) ---
		BoundedToolDescriptor{
			tool:    make_tool('llama_inspect_gguf', 'GGUF Header & Quantization Inspector (llama.v)',
				'Pure-V bounded GGUF v2/v3 header, KV metadata, and tensor quantization inspector confined to workspace_root.',
				'{"type":"object","additionalProperties":false,"required":["path"],"properties":{"path":{"type":"string","minLength":1},"max_tensors":{"type":"integer","minimum":1,"maximum":256}}}',
				'ui://vlang-science/llm', '', true)
			handler: run_llama_inspect_gguf
		},
		BoundedToolDescriptor{
			tool:    make_tool('llama_memory_budget', 'LLM Quantization & KV-Cache Estimator (llama.v)',
				'Estimates weights, GQA KV-cache, and activation VRAM/RAM budgets across f16/bf16/q8_0/q6_k/q5_k/q4_k_m/q4_0/q3_k/q2_k.',
				'{"type":"object","additionalProperties":false,"properties":{"params_billions":{"type":"number"},"quant":{"type":"string","enum":["f32","f16","bf16","q8_0","q6_k","q5_k","q4_k_m","q4_0","q3_k","q2_k"]},"n_layers":{"type":"integer","minimum":1},"n_kv_heads":{"type":"integer","minimum":1},"head_dim":{"type":"integer","minimum":1},"context_length":{"type":"integer","minimum":1},"batch_size":{"type":"integer","minimum":1},"kv_dtype":{"type":"string","enum":["f32","f16","bf16","q8_0","q4_0"]}}}',
				'ui://vlang-science/llm', '', true)
			handler: run_llama_memory_budget
		},
		// --- LangChainV (3 tools) ---
		BoundedToolDescriptor{
			tool:    make_tool('langchainv_render_prompt', 'Deterministic Redacted Prompt Renderer (LangChainV)',
				'Validates variables and formats langchainv.prompts.StringTemplate prompts while redacting secret-like variables via x.secret.',
				'{"type":"object","additionalProperties":false,"required":["template"],"properties":{"template":{"type":"string","minLength":1,"maxLength":16384},"values":{"type":"object"}}}',
				'ui://vlang-science/langchain', '', true)
			handler: run_langchainv_render_prompt
		},
		BoundedToolDescriptor{
			tool:    make_tool('langchainv_dedup_similarity', 'LSH & SimHash Document Deduplication (LangChainV)',
				'Computes pairwise MinHash Jaccard and SimHash similarity and flags near-duplicates via vlib/x/lsh.',
				'{"type":"object","additionalProperties":false,"required":["documents"],"properties":{"documents":{"type":"array","minItems":2,"maxItems":${policy.max_docs},"items":{"type":"string"}},"threshold":{"type":"number"},"num_perm":{"type":"integer","minimum":8,"maximum":256}}}',
				'ui://vlang-science/langchain', '', true)
			handler: run_langchainv_dedup_similarity
		},
		BoundedToolDescriptor{
			tool:    make_tool('langchainv_eval_trace', 'Agent Eval Grader & Redacted OTLP Trace (LangChainV)',
				'Grades exact match, tool trajectories, and latency/token budgets via langchainv.evals and exports secret-redacted OTLP spans.',
				'{"type":"object","additionalProperties":false,"properties":{"actual_output":{"type":"string"},"expected_output":{"type":"string"},"case_insensitive":{"type":"boolean"},"actual_tools":{"type":"array","items":{"type":"string"}},"expected_tools":{"type":"array","items":{"type":"string"}},"strict_order":{"type":"boolean"},"latency_ms":{"type":"integer","minimum":0},"max_latency_ms":{"type":"integer","minimum":1},"tokens_used":{"type":"integer","minimum":0},"max_tokens":{"type":"integer","minimum":1},"span_attributes":{"type":"object"}}}',
				'ui://vlang-science/langchain', '', true)
			handler: run_langchainv_eval_trace
		},
		// --- VSciML (3 tools) ---
		BoundedToolDescriptor{
			tool:    make_tool('vsciml_pinn_1d', 'Bounded 1D Poisson PINN (VSciML)',
				'Trains a bounded 1D Poisson Physics-Informed Neural Network via vsciml.pinn (epochs <= ${policy.max_pinn_epochs}).',
				'{"type":"object","additionalProperties":false,"properties":{"rhs_mode":{"type":"string","enum":["sin_pi","constant"]},"bc_left":{"type":"number"},"bc_right":{"type":"number"},"epochs":{"type":"integer","minimum":1,"maximum":${policy.max_pinn_epochs}},"n_collocation":{"type":"integer","minimum":3,"maximum":${policy.max_pinn_collocation}},"hidden_dim":{"type":"integer","minimum":4,"maximum":${policy.max_pinn_hidden_dim}},"seed":{"type":"integer","minimum":0}}}',
				'ui://vlang-science/vsciml', 'optional', true)
			handler: run_vsciml_pinn_1d
		},
		BoundedToolDescriptor{
			tool:    make_tool('vsciml_heat_neural_ode', '1D Heat PINN & Neural ODE Adjoint (VSciML)',
				'Runs bounded 1D Heat equation PINN training (vsciml.pinn.solve_heat_1d) or Neural ODE forward + adjoint gradient sensitivity.',
				'{"type":"object","additionalProperties":false,"properties":{"mode":{"type":"string","enum":["heat_pinn","neural_ode"]},"alpha":{"type":"number"},"t_end":{"type":"number"},"epochs":{"type":"integer","minimum":1,"maximum":200},"n_collocation":{"type":"integer","minimum":3,"maximum":${policy.max_pinn_collocation}},"hidden_dim":{"type":"integer","minimum":2,"maximum":${policy.max_pinn_hidden_dim}},"y0":{"type":"array","minItems":1,"maxItems":4,"items":{"type":"number"}},"seed":{"type":"integer","minimum":0}}}',
				'ui://vlang-science/vsciml', 'optional', true)
			handler: run_vsciml_heat_neural_ode
		},
		BoundedToolDescriptor{
			tool:    make_tool('vsciml_sindy_uq', 'SINDy Equation Discovery & Laplace UQ (VSciML)',
				'Discovers sparse governing ODEs via vsciml.sindy.fit_stlsq or computes Bayesian 1D uncertainty quantification via vsciml.uq.fit_laplace_1d.',
				'{"type":"object","additionalProperties":false,"properties":{"mode":{"type":"string","enum":["sindy","laplace_uq"]},"times":{"type":"array","items":{"type":"number"}},"states":{"type":"array","items":{"type":"array","items":{"type":"number"}}},"poly_order":{"type":"integer","minimum":1,"maximum":4},"threshold":{"type":"number"},"xs":{"type":"array","items":{"type":"number"}},"ys":{"type":"array","items":{"type":"number"}},"query_xs":{"type":"array","items":{"type":"number"}},"basis_degree":{"type":"integer","minimum":1,"maximum":8},"noise_std":{"type":"number"}}}',
				'ui://vlang-science/vsciml', '', true)
			handler: run_vsciml_sindy_uq
		},
		// --- VSim (2 tools) ---
		BoundedToolDescriptor{
			tool:    make_tool('vsim_step_sim', 'Simulation-Only Control Rollout (VSim)',
				'Runs bounded CartPole + PID simulation under vsim.safety.SafetyInterlock (simulation_only, steps <= ${policy.max_sim_steps}).',
				'{"type":"object","additionalProperties":false,"properties":{"steps":{"type":"integer","minimum":1,"maximum":${policy.max_sim_steps}},"dt":{"type":"number"},"kp":{"type":"number"},"ki":{"type":"number"},"kd":{"type":"number"},"init_theta":{"type":"number"}}}',
				'ui://vlang-science/vsim', '', true)
			handler: run_vsim_step_sim
		},
		BoundedToolDescriptor{
			tool:    make_tool('vsim_robotics_rl', 'Simulation-Only Robotics, MPC & RL (VSim)',
				'Runs bounded simulation-only DoublePendulum, Planar2LinkArm, CartPole MPC, or REINFORCE/Q-Learning RL (simulation_only=true unconditionally).',
				'{"type":"object","additionalProperties":false,"properties":{"mode":{"type":"string","enum":["double_pendulum","planar_arm","mpc_cartpole","rl_reinforce","rl_qlearning"]},"steps":{"type":"integer","minimum":1,"maximum":${policy.max_sim_steps}},"dt":{"type":"number"},"episodes":{"type":"integer","minimum":20,"maximum":${policy.max_rl_episodes}},"horizon":{"type":"integer","minimum":2,"maximum":30},"theta1":{"type":"number"},"theta2":{"type":"number"},"seed":{"type":"integer","minimum":0}}}',
				'ui://vlang-science/vsim', 'optional', true)
			handler: run_vsim_robotics_rl
		},
		// --- Studio Bridge (3 tools) ---
		BoundedToolDescriptor{
			tool:    make_tool('studio_notebook_inspect', 'Studio Notebook Validator & Inspector (Studio)',
				'Validates .vnb.json or .ipynb notebooks (inline or workspace-confined), verifies DAG acyclicity, and returns topological cell order.',
				'{"type":"object","additionalProperties":false,"properties":{"path":{"type":"string"},"notebook_json":{"type":"string"}}}',
				'ui://vlang-science/workbench', '', true)
			handler: run_studio_notebook_inspect
		},
		BoundedToolDescriptor{
			tool:    make_tool('studio_pipeline_validate', 'Studio Visual Pipeline DAG Compiler (Studio)',
				'Validates visual pipeline DAG nodes/edges against verified Science MCP tools and emits a cycle-free topological execution plan.',
				'{"type":"object","additionalProperties":false,"required":["nodes"],"properties":{"name":{"type":"string"},"nodes":{"type":"array","minItems":1,"maxItems":${policy.max_pipeline_nodes},"items":{"type":"object"}},"edges":{"type":"array","items":{"type":"object"}}}}',
				'ui://vlang-science/workbench', '', true)
			handler: run_studio_pipeline_validate
		},
		BoundedToolDescriptor{
			tool:    make_tool('studio_template_catalog', 'Studio 10-Domain Template Catalog (Studio)',
				'Returns curated starter notebook and pipeline templates across all 10 Vlang Science domains with linked ui:// MCP App views.',
				'{"type":"object","additionalProperties":false,"properties":{"domain":{"type":"string","enum":["vsl","vtl","vdl","vql","vpqc","llama","langchainv","vsciml","vsim","studio"]}}}',
				'ui://vlang-science/workbench', '', true)
			handler: run_studio_template_catalog
		},
		// --- Ecosystem (1 tool) ---
		BoundedToolDescriptor{
			tool:    make_tool('ecosystem_version_check', 'Vlang Science Ecosystem Version & Gate Check',
				'Reports installed v.mod versions, CPU vs hardware-unverified GPU maturity tiers, and vpqc expert-review gate status.',
				'{"type":"object","additionalProperties":false,"properties":{"include_unverified_backends":{"type":"boolean"}}}',
				'ui://vlang-science/workbench', '', true)
			handler: run_ecosystem_version_check
		},
	]
}

// register_default_tools validates and registers all bounded Science MCP tools on `srv` with cooperative cancellation, progress, and MCP Tasks support.
pub fn register_default_tools(mut srv mcp.Server, policy ToolPolicy) ![]string {
	descriptors := default_tool_descriptors(policy)
	mut registered_names := []string{cap: descriptors.len}
	for desc in descriptors {
		if is_forbidden_exec_tool(desc.tool.name) {
			return error('tools.register_default_tools: refused forbidden arbitrary-execution tool `${desc.tool.name}`')
		}
		handler_fn := desc.handler
		tool_name := desc.tool.name
		supports_tasks := desc.tool.execution.task_support in ['optional', 'required']
		srv.add_tool(desc.tool, fn [handler_fn, policy, tool_name, supports_tasks] (ctx mcp.Context, arguments string) !mcp.ToolResult {
			if ctx.is_cancelled() {
				return error('science-mcp: request cancelled')
			}
			if supports_tasks && ctx.can_run_as_task() {
				return ctx.run_as_task()
			}
			if ctx.task_id != '' {
				ctx.set_task_message('Running ${tool_name}...')
			} else {
				ctx.notify_progress(0.0, 1.0, 'Starting ${tool_name}')
			}
			output := handler_fn(arguments, policy)!
			if ctx.is_cancelled() {
				return error('science-mcp: request cancelled')
			}
			if ctx.task_id != '' {
				ctx.set_task_message('Completed ${tool_name}')
			} else {
				ctx.notify_progress(1.0, 1.0, 'Completed ${tool_name}')
			}
			return mcp.tool_text_result(output)
		})!
		registered_names << desc.tool.name
	}
	return registered_names
}

// BoundedLangChainTool adapts a bounded Science MCP tool to the `langchainv.tools.Tool` interface.
pub struct BoundedLangChainTool {
pub:
	tool_spec lc_tools.ToolSpec
	policy    ToolPolicy
	handler   fn (string, ToolPolicy) !string @[required]
}

// spec returns the LangChainV `ToolSpec` for this bounded tool.
pub fn (t BoundedLangChainTool) spec() lc_tools.ToolSpec {
	return t.tool_spec
}

// call executes this bounded tool under `ToolPolicy` inside a LangChainV agent context.
pub fn (t BoundedLangChainTool) call(mut ctx context.Context, input string) !string {
	ctx_err := ctx.err()
	if ctx_err !is none {
		return ctx_err
	}
	return t.handler(input, t.policy)
}

// to_langchain_tools exports all default bounded Science MCP tools as `langchainv.tools.Tool` values.
pub fn to_langchain_tools(policy ToolPolicy) ![]lc_tools.Tool {
	descriptors := default_tool_descriptors(policy)
	mut out := []lc_tools.Tool{cap: descriptors.len}
	for desc in descriptors {
		params := json.decode[json.Any](desc.tool.input_schema)!
		out << BoundedLangChainTool{
			tool_spec: lc_tools.ToolSpec{
				name:        desc.tool.name
				description: desc.tool.description
				parameters:  params
			}
			policy:    policy
			handler:   desc.handler
		}
	}
	return out
}
