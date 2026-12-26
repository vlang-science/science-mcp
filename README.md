<div align="center">
  <p>
    <img
      width="188"
      height="188"
      src="assets/science-mcp-logo.svg"
      alt="Science MCP protocol logo"
    >
  </p>
  <h1>Science MCP - Vlang Science Model Context Protocol Server, Apps &amp; Skills</h1>

[Vlang Science](https://github.com/vlang-science) |
[vlang.io](https://vlang.io) |
[Portal](https://vlang-science.github.io/) |
[Architecture](./docs/ARCHITECTURE.md) |
[Security Boundaries](./docs/SECURITY_TOOL_BOUNDARIES.md) |
[Roadmap](./ROADMAP.md) |
[Examples](./examples/) |
[Benchmarks](./benchmarks/RESULTS.md) |
[Contributing](CONTRIBUTING.md)

[![Science MCP CI][cibadge]][ciurl]
[![V Lint][lintbadge]][linturl]
[![Danger PR Policy][dangerbadge]][dangerurl]
[![MegaLinter][mlbadge]][mlurl]
[![License: MIT][licensebadge]][licenseurl]

</div>

Native [Model Context Protocol](https://modelcontextprotocol.io/) server, 32 bounded scientific
tools covering all 10 Vlang Science domains, 10 embedded WCAG 2.2 AA MCP Apps
(`ui://vlang-science/*`), async MCP Tasks, Server Card discovery, `completion/complete`
autocompletion, read-only ecosystem resources, and 8 reusable agent skills. Built directly on V
`0.5.3` (`d339825c96`) `vlib/mcp` (`2025-11-25` stateful &amp; `2026-07-28` stateless, stdio +
Streamable HTTP with `Origin` validation, rate limiting, and Prometheus metrics) with **zero
arbitrary code execution by default**. Ready to run standalone (`cmd/science-mcp`) or mount
in-process inside **Vlang Science Studio** via `ScienceMCPServer.http_handler()`.

## Honest Maturity &amp; Safety Disclosure

- **Release `v0.2.0`:** Exposes 32 typed, bounded scientific tools across all 10 Vlang Science
  domains, 10 embedded zero-CDN WCAG 2.2 AA MCP App views (`ui://vlang-science/*`), 3 read-only
  resources + 1 template, 2 workflow prompts with `completion/complete`, 8 agent skills, and
  optional async MCP Tasks (`tasks/get`, `tasks/cancel`).
- **Zero Arbitrary Execution Default (`ADR-008`):** No `run_shell`, `eval_v_code`, or unrestricted
  `os.execute` tool is registered by default.
- **Hardware &amp; Cryptography Status:** CPU backends are verified in CI; GPU backends (`CUDA`,
  `Vulkan`, `OpenCL`) remain **`hardware-unverified`**; `vpqc` remains **`draft/unaudited`**
  pending independent cryptographic expert review (and zero private keys are ever exported:
  ephemeral self-tests wrap markers in `x.secret.Secret` and wipe key/shared-secret buffers via
  `crypto.subtle.secure_zero` and `.zeroize()`); `vsim` runs strictly in
  `DeploymentMode.simulation_only`.

## Architecture

```mermaid
flowchart LR
  Host[MCP Host / Studio / Coding Agent] -->|stdio or Streamable HTTP + Origin check| Server[science_mcp.server / vlib/mcp]
  Server --> Tools[science_mcp.tools: 32 Bounded Typed Tools + Tasks]
  Server --> UI[science_mcp.ui: 10 Embedded WCAG 2.2 AA MCP Apps]
  Server --> Resources[science_mcp.resources: Matrix, ADRs, Prompts, Completions]
  Server --> Skills[science_mcp.skills: 8 Version-Aware SKILL.md]
  Tools --> VSL[vsl: la / ode / fft / stats / roots / ml]
  Tools --> VTL[vtl: svd / cov / autograd / layer flops]
  Tools --> VDL[vdl: CSV / JSONL / Parquet / lazy / x.sketches]
  Tools --> VQL[vql: statevector / density / stabilizer / QASM3 / QEC / VQE]
  Tools --> VPQC[vpqc: zero-secret FIPS 203/204/205 + NIST IR 8547 audit]
  Tools --> LLM[llama.v: pure-V GGUF header + KV-cache budget]
  Tools --> LC[langchainv: redacted prompts / x.lsh / evals / OTLP]
  Tools --> VSciML[vsciml: Poisson & Heat PINN / NeuralODE / SINDy / Laplace UQ]
  Tools --> VSim[vsim: simulation-only CartPole / DoublePendulum / Arm / MPC / RL]
  Tools --> Studio[studio: .vnb.json/.ipynb validator / DAG compiler / catalog]
```

## Installation &amp; VPM Symlink Contract

Because V module identifiers disallow hyphens (`-`), `v.mod` declares `name: 'science_mcp'` while
the repository name is `science-mcp`. After installing, create the module symlink so
`import science_mcp.*` resolves cleanly:

```bash
v install https://github.com/vlang-science/science-mcp
ln -sfn ~/.vmodules/science-mcp ~/.vmodules/science_mcp
```

Pinned dependencies in `v.mod`: `vsl@v0.2.0-beta.7`, `vtl@v0.2.0-beta.7`, `vql@v0.3.0`,
`vdl@v0.1.0`, `vpqc@v0.4.0`, `vsciml@v0.1.0`, `vsim@v0.1.0`, and `langchainv@v0.2.0`.

## Domain Coverage (32 Bounded Tools + 10 MCP Apps)

| Domain | Tools | Linked MCP App (`ui://`) |
|---|---|---|
| **VSL** (6) | `vsl_solve_linear`, `vsl_ode_rk45`, `vsl_fft_spectrum`, `vsl_stats_inference`, `vsl_roots_integrate`, `vsl_ml_analyze` | `ui://vlang-science/vsl` |
| **VTL** (3) | `vtl_tensor_stats`, `vtl_autograd_check`, `vtl_layer_analyzer` | `ui://vlang-science/vtl` |
| **VDL** (3) | `vdl_query_summary`, `vdl_filter_aggregate`, `vdl_profile_sketches` | `ui://vlang-science/vdl` |
| **VQL** (4) | `vql_simulate_circuit`, `vql_qasm3_analyze`, `vql_qec_decode`, `vql_variational_qis` | `ui://vlang-science/vql` |
| **VPQC** (2) | `vpqc_params_selftest`, `vpqc_audit_migration` | `ui://vlang-science/vpqc` |
| **llama.v / GGUF** (2) | `llama_inspect_gguf`, `llama_memory_budget` | `ui://vlang-science/llm` |
| **LangChainV** (3) | `langchainv_render_prompt`, `langchainv_dedup_similarity`, `langchainv_eval_trace` | `ui://vlang-science/langchain` |
| **VSciML** (3) | `vsciml_pinn_1d`, `vsciml_heat_neural_ode`, `vsciml_sindy_uq` | `ui://vlang-science/vsciml` |
| **VSim** (2) | `vsim_step_sim`, `vsim_robotics_rl` | `ui://vlang-science/vsim` |
| **Studio &amp; Ecosystem** (4) | `studio_notebook_inspect`, `studio_pipeline_validate`, `studio_template_catalog`, `ecosystem_version_check` | `ui://vlang-science/workbench` |

## Quick Start

```v
module main

import mcp
import os
import science_mcp.server

fn main() {
	mut srv := server.new_science_mcp_server(workspace_root: os.getwd()) or { panic(err) }
	mut client := srv.connect_in_process('quickstart-client', '0.2.0')
	defer {
		client.close()
	}
	client.initialize() or { panic(err) }
	res := client.send_request(mcp.Request{
		id:     '1'
		method: 'tools/call'
		params: '{"name":"vsl_solve_linear","arguments":{"a":[[2.0,1.0],[1.0,3.0]],"b":[1.0,2.0]}}'
	}) or { panic(err) }
	println(res.result)
}
```

## Run as Standalone CLI (`cmd/science-mcp`)

Build the standalone CLI binary and connect any MCP client (or mount `srv.http_handler()` in-process inside Vlang Science Studio):

```bash
v -prod -o science-mcp cmd/science-mcp
./science-mcp --version
./science-mcp --list-tools
./science-mcp --list-ui
./science-mcp --server-card
./science-mcp --stdio                # MCP over stdio (pure JSON-RPC on stdout, logs on stderr)
./science-mcp --http 127.0.0.1:7337  # Streamable HTTP + /.well-known/mcp/server-card.json
```

Client configuration (stdio transport):

```json
{ "command": "science-mcp", "args": ["--stdio"] }
```

## Examples &amp; Benchmarks

- Runnable examples (`examples/`): `examples/stdio_server`, `examples/stdio_roundtrip`, `examples/http_origin_and_tools`,
  `examples/skills_and_resources`
- Single-core `-prod` benchmarks (`taskset -c 0`): [`benchmarks/RESULTS.md`](benchmarks/RESULTS.md)
  (`v run benchmarks/run_benchmarks.vsh`)
- PNG logo asset: [`assets/science-mcp-logo.png`](assets/science-mcp-logo.png)

## Verification

```bash
./bin/test
./bin/test --prod
v run tools/audit_public_docs.vsh --summary
node --test .github/danger/dangerfile.test.mjs
```

## License

MIT. See [`LICENSE`](LICENSE).

[cibadge]: https://github.com/vlang-science/science-mcp/actions/workflows/ci.yml/badge.svg
[ciurl]: https://github.com/vlang-science/science-mcp/actions/workflows/ci.yml
[lintbadge]: https://github.com/vlang-science/science-mcp/actions/workflows/v-lint.yml/badge.svg
[linturl]: https://github.com/vlang-science/science-mcp/actions/workflows/v-lint.yml
[dangerbadge]: https://github.com/vlang-science/science-mcp/actions/workflows/danger.yml/badge.svg
[dangerurl]: https://github.com/vlang-science/science-mcp/actions/workflows/danger.yml
[mlbadge]: https://github.com/vlang-science/science-mcp/actions/workflows/mega-linter.yml/badge.svg
[mlurl]: https://github.com/vlang-science/science-mcp/actions/workflows/mega-linter.yml
[licensebadge]: https://img.shields.io/badge/License-MIT-blue.svg
[licenseurl]: LICENSE
