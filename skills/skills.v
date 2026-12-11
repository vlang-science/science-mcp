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

// default_skill_specs returns the built-in version-aware Vlang Science agent skills.
pub fn default_skill_specs() []SkillSpec {
	return [
		SkillSpec{
			id:          'vlang-science-ecosystem'
			name:        'vlang-science-ecosystem'
			description: 'Acyclic Vlang Science stack overview, module boundaries (vsl, vtl, vql, vpqc, vdl, vsciml, vsim, langchainv, studio, science-mcp), and workstation-safe verification rules.'
			version:     '0.1.0'
			markdown:    '---\nname: vlang-science-ecosystem\ndescription: Acyclic Vlang Science stack overview, module boundaries, and workstation-safe verification.\n---\n\n# Vlang Science Ecosystem Skill (`science-mcp v0.1.0`)\n\n## Package Graph & Versions\n- `vsl` (`v0.2.0-beta.6`): BLAS/LAPACK, dense/sparse linear algebra, ODEs, stats, FFT, classical ML, compute dispatch.\n- `vtl` (`v0.2.0-beta.6`): N-dimensional `Tensor[T]`, autograd, neural networks (depends on `vsl`).\n- `vql` (`v0.3.0`): Pure-V quantum circuits, statevector/density-matrix/stabilizer/MPS simulation, QIS, algorithms, QEC (`dependencies: []`).\n- `vpqc` (`v0.4.0`): Isolated post-quantum cryptography (`dependencies: []`, `draft`/`unaudited` pending expert review gate).\n- `vdl` (`v0.1.0`): Typed columnar `Series`, `DataFrame`, Arrow IPC, Parquet subset, lazy query engine, vector similarity.\n- `vsciml` (`v0.1.0`): PINNs, Neural ODEs, Neural Operators (FNO/DeepONet), SINDy, UQ.\n- `vsim` (`v0.1.0`): Physics, robotics, control (PID/LQR/MPC), RL (`DeploymentMode.simulation_only` default).\n- `langchainv` (`v0.2.0`): Composable LLM chains, agents, memory, and `vlib/mcp` bridge (`dependencies: []`).\n- `science-mcp` (`0.1.0`, module `science_mcp`): Bounded MCP server (`vlib/mcp` `2025-11-25` & `2026-07-28`) with zero default arbitrary code execution.\n\n## Safety & Verification Rules\n- Invoke `v` from `$VMODULES` parent using `VJOBS=1 -no-parallel -cc gcc` under `flock` + `systemd-run` (`MemoryMax=2G`, `MemorySwapMax=0`).\n- Always maintain `ln -sfn ~/.vmodules/science-mcp ~/.vmodules/science_mcp` so `import science_mcp.*` resolves cleanly.\n- Never assume CUDA/Vulkan/OpenCL backends are hardware-verified; default CPU execution is the verified reference tier.\n'
		},
		SkillSpec{
			id:          'vsl-vtl-numerical'
			name:        'vsl-vtl-numerical'
			description: 'Using bounded vsl.la dense linear solvers, vsl.ode RK45 adaptive integrators, and vdl read-only tabular inspection safely.'
			version:     '0.1.0'
			markdown:    '---\nname: vsl-vtl-numerical\ndescription: Bounded VSL linear algebra, ODE integration, and VDL read-only dataset inspection.\n---\n\n# VSL, VTL & VDL Numerical Skill (`vsl v0.2.0-beta.6`, `vtl v0.2.0-beta.6`, `vdl v0.1.0`)\n\n## Bounded MCP Tools\n- `vsl_solve_linear`: Solves dense $Ax = b$ via `vsl.la.den_solve` with dimension cap $1 \\le N \\le 256$ and finite/residual checks.\n- `vsl_ode_rk45`: Integrates bounded IVPs (`harmonic`, `damped`, `exponential`) via Dormand-Prince `vsl.ode.solve_rk45` with `max_steps <= 5000`.\n- `vdl_query_summary`: Read-only CSV/JSONL schema and summary statistics via `vdl.io.codecs` and `vdl.frame.DataFrame` within the allowlisted `workspace_root`.\n\n## Best Practices\n- Prefer `vsl.la` and `vsl.stats` over reimplementing BLAS/LAPACK loops.\n- Always check `math.is_finite` and bounds before allocating matrices or reading untrusted files.\n'
		},
		SkillSpec{
			id:          'vql-vpqc-quantum-crypto'
			name:        'vql-vpqc-quantum-crypto'
			description: 'Quantum simulation memory bounds in vql (statevector <= 14, Clifford <= 100) and strict vpqc cryptographic isolation.'
			version:     '0.1.0'
			markdown:    '---\nname: vql-vpqc-quantum-crypto\ndescription: Bounded VQL quantum circuit simulation and VPQC cryptographic isolation boundaries.\n---\n\n# VQL & VPQC Skill (`vql v0.3.0`, `vpqc v0.4.0`)\n\n## Quantum Simulation Bounds (`vql_simulate_circuit`)\n- `statevector`: capped at `n_qubits <= 14` ($2^{14} = 16384$ amplitudes) with `vql.sim.SimulationConfig` OOM admission.\n- `stabilizer`: capped at `n_qubits <= 100` using Aaronson-Gottesman Clifford tableaux (`h`, `x`, `y`, `z`, `s`, `sdg`, `cx`, `cz`, `cy`, `swap` only; non-Clifford gates are rejected).\n- `vql` uses canonical **little-endian** qubit ordering (`q_0` = LSB).\n\n## Post-Quantum Cryptography Isolation (`vpqc`)\n- `vpqc` maintains `dependencies: []` and zero `libcrypto` in default Pure-V builds (`ADR-004`).\n- `science-mcp` NEVER exposes `vpqc` private keys or signing secrets via MCP tools; `ecosystem_version_check` reports `vpqc` expert-review gate status (`draft`/`unaudited` until independent cryptographic audit).\n'
		},
		SkillSpec{
			id:          'vsciml-vsim-bounded-tools'
			name:        'vsciml-vsim-bounded-tools'
			description: 'Bounded 1D PINN PDE solving via vsciml and simulation-only robotics control stepping via vsim.'
			version:     '0.1.0'
			markdown:    "---\nname: vsciml-vsim-bounded-tools\ndescription: Bounded VSciML 1D PINNs and VSim simulation-only control loops.\n---\n\n# VSciML & VSim Bounded Tools Skill (`vsciml v0.1.0`, `vsim v0.1.0`)\n\n## Tools\n- `vsciml_pinn_1d`: Solves 1D Poisson `-u''(x) = f(x)` on `[0, 1]` using `vsciml.pinn.solve_poisson_1d` (`epochs <= 500`, `n_collocation <= 64`, `hidden_dim <= 32`).\n- `vsim_step_sim`: Runs closed-loop `CartPole` + `PIDController` simulation gated by `vsim.safety.SafetyInterlock` (`DeploymentMode.simulation_only`, `steps <= 2000`, `0 < dt <= 0.1`).\n\n## Safety Invariant\n- Physical hardware actuation is unconditionally disabled in `science-mcp` (`ADR-008`).\n"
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
