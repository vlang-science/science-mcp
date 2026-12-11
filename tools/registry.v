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

// default_tool_descriptors returns the 7 bounded, typed Science MCP tools (zero arbitrary-exec tools).
pub fn default_tool_descriptors(policy ToolPolicy) []BoundedToolDescriptor {
	return [
		BoundedToolDescriptor{
			tool:    mcp.Tool{
				name:         'vsl_solve_linear'
				title:        'Solve Dense Linear System (VSL)'
				description:  'Solves bounded dense A*x = b via vsl.la.den_solve (dimension N in 1..${policy.max_matrix_dim}).'
				input_schema: '{"type":"object","additionalProperties":false,"required":["a","b"],"properties":{"a":{"type":"array","minItems":1,"maxItems":${policy.max_matrix_dim},"items":{"type":"array","items":{"type":"number"}}},"b":{"type":"array","minItems":1,"maxItems":${policy.max_matrix_dim},"items":{"type":"number"}}}}'
				annotations:  mcp.ToolAnnotations{
					title:            'VSL Dense Linear Solver'
					read_only_hint:   true
					destructive_hint: false
					idempotent_hint:  true
					open_world_hint:  false
				}
			}
			handler: run_vsl_solve_linear
		},
		BoundedToolDescriptor{
			tool:    mcp.Tool{
				name:         'vsl_ode_rk45'
				title:        'Adaptive ODE RK45 Integrator (VSL)'
				description:  'Integrates bounded ODE IVPs (harmonic, damped, exponential) via vsl.ode.solve_rk45 (max_steps <= ${policy.max_ode_steps}).'
				input_schema: '{"type":"object","additionalProperties":false,"required":["system","y0","t_end"],"properties":{"system":{"type":"string","enum":["harmonic","damped","exponential"]},"y0":{"type":"array","minItems":1,"maxItems":8,"items":{"type":"number"}},"t_start":{"type":"number"},"t_end":{"type":"number"},"params":{"type":"array","maxItems":8,"items":{"type":"number"}},"max_steps":{"type":"integer","minimum":1,"maximum":${policy.max_ode_steps}}}}'
				annotations:  mcp.ToolAnnotations{
					title:            'VSL RK45 ODE Solver'
					read_only_hint:   true
					destructive_hint: false
					idempotent_hint:  true
					open_world_hint:  false
				}
			}
			handler: run_vsl_ode_rk45
		},
		BoundedToolDescriptor{
			tool:    mcp.Tool{
				name:         'vdl_query_summary'
				title:        'Read-Only Dataset Summary (VDL)'
				description:  'Reads CSV or JSONL files strictly inside workspace_root and returns schema & summary statistics (path-traversal protected).'
				input_schema: '{"type":"object","additionalProperties":false,"required":["path"],"properties":{"path":{"type":"string","minLength":1},"format":{"type":"string","enum":["auto","csv","jsonl"]},"limit_rows":{"type":"integer","minimum":1,"maximum":${policy.max_query_rows}}}}'
				annotations:  mcp.ToolAnnotations{
					title:            'VDL Bounded Dataset Inspector'
					read_only_hint:   true
					destructive_hint: false
					idempotent_hint:  true
					open_world_hint:  false
				}
			}
			handler: run_vdl_query_summary
		},
		BoundedToolDescriptor{
			tool:    mcp.Tool{
				name:         'vql_simulate_circuit'
				title:        'Bounded Quantum Circuit Simulator (VQL)'
				description:  'Simulates quantum circuits via vql.sim (statevector <= ${policy.max_statevector_qubits} qubits, Clifford stabilizer <= ${policy.max_stabilizer_qubits} qubits).'
				input_schema: '{"type":"object","additionalProperties":false,"required":["n_qubits"],"properties":{"backend":{"type":"string","enum":["statevector","stabilizer"]},"n_qubits":{"type":"integer","minimum":1,"maximum":${policy.max_stabilizer_qubits}},"preset":{"type":"string","enum":["bell","ghz"]},"gates":{"type":"array","maxItems":${policy.max_circuit_gates},"items":{"type":"object","required":["op","targets"],"properties":{"op":{"type":"string"},"targets":{"type":"array","items":{"type":"integer"}}}}},"shots":{"type":"integer","minimum":0,"maximum":${policy.max_shots}},"seed":{"type":"integer","minimum":0}}}'
				annotations:  mcp.ToolAnnotations{
					title:            'VQL Quantum Circuit Simulator'
					read_only_hint:   true
					destructive_hint: false
					idempotent_hint:  true
					open_world_hint:  false
				}
			}
			handler: run_vql_simulate_circuit
		},
		BoundedToolDescriptor{
			tool:    mcp.Tool{
				name:         'vsciml_pinn_1d'
				title:        'Bounded 1D Poisson PINN (VSciML)'
				description:  'Trains a bounded 1D Poisson Physics-Informed Neural Network via vsciml.pinn (epochs <= ${policy.max_pinn_epochs}).'
				input_schema: '{"type":"object","additionalProperties":false,"properties":{"rhs_mode":{"type":"string","enum":["sin_pi","constant"]},"bc_left":{"type":"number"},"bc_right":{"type":"number"},"epochs":{"type":"integer","minimum":1,"maximum":${policy.max_pinn_epochs}},"n_collocation":{"type":"integer","minimum":3,"maximum":${policy.max_pinn_collocation}},"hidden_dim":{"type":"integer","minimum":4,"maximum":${policy.max_pinn_hidden_dim}},"seed":{"type":"integer","minimum":0}}}'
				annotations:  mcp.ToolAnnotations{
					title:            'VSciML 1D PINN Solver'
					read_only_hint:   true
					destructive_hint: false
					idempotent_hint:  true
					open_world_hint:  false
				}
			}
			handler: run_vsciml_pinn_1d
		},
		BoundedToolDescriptor{
			tool:    mcp.Tool{
				name:         'vsim_step_sim'
				title:        'Simulation-Only Control Rollout (VSim)'
				description:  'Runs bounded CartPole + PID simulation under vsim.safety.SafetyInterlock (simulation_only, steps <= ${policy.max_sim_steps}).'
				input_schema: '{"type":"object","additionalProperties":false,"properties":{"steps":{"type":"integer","minimum":1,"maximum":${policy.max_sim_steps}},"dt":{"type":"number"},"kp":{"type":"number"},"ki":{"type":"number"},"kd":{"type":"number"},"init_theta":{"type":"number"}}}'
				annotations:  mcp.ToolAnnotations{
					title:            'VSim Simulation-Only Stepper'
					read_only_hint:   true
					destructive_hint: false
					idempotent_hint:  true
					open_world_hint:  false
				}
			}
			handler: run_vsim_step_sim
		},
		BoundedToolDescriptor{
			tool:    mcp.Tool{
				name:         'ecosystem_version_check'
				title:        'Vlang Science Ecosystem Version & Gate Check'
				description:  'Reports installed v.mod versions, CPU vs hardware-unverified GPU maturity tiers, and vpqc expert-review gate status.'
				input_schema: '{"type":"object","additionalProperties":false,"properties":{"include_unverified_backends":{"type":"boolean"}}}'
				annotations:  mcp.ToolAnnotations{
					title:            'Ecosystem Version & Maturity Audit'
					read_only_hint:   true
					destructive_hint: false
					idempotent_hint:  true
					open_world_hint:  false
				}
			}
			handler: run_ecosystem_version_check
		},
	]
}

// register_default_tools validates and registers all bounded Science MCP tools on `srv`.
pub fn register_default_tools(mut srv mcp.Server, policy ToolPolicy) ![]string {
	descriptors := default_tool_descriptors(policy)
	mut registered_names := []string{cap: descriptors.len}
	for desc in descriptors {
		if is_forbidden_exec_tool(desc.tool.name) {
			return error('tools.register_default_tools: refused forbidden arbitrary-execution tool `${desc.tool.name}`')
		}
		handler_fn := desc.handler
		srv.add_tool(desc.tool, fn [handler_fn, policy] (ctx mcp.Context, arguments string) !mcp.ToolResult {
			if ctx.is_cancelled() {
				return error('science-mcp: request cancelled')
			}
			output := handler_fn(arguments, policy)!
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
