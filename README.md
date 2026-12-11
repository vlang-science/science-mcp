<div align="center">
  <p>
    <img
      width="188"
      height="188"
      src="assets/science-mcp-logo.svg"
      alt="Science MCP protocol logo"
    >
  </p>
  <h1>Science MCP — Vlang Science Model Context Protocol Server &amp; Skills</h1>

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

Native [Model Context Protocol](https://modelcontextprotocol.io/) server, bounded scientific tool
suite, read-only ecosystem resources, and reusable agent skills for the Vlang Science stack—built
directly on V `0.5.3` (`2ff4c3d`) `vlib/mcp` (`2025-11-25` stateful &amp; `2026-07-28` stateless,
stdio + Streamable HTTP with `Origin` validation) with **zero arbitrary code execution by
default**.

## Honest Maturity &amp; Safety Disclosure

- **Vertical Slice (`v0.1.0`):** `science-mcp` is an initial `v0.1.0` release exposing 7 typed,
  bounded scientific tools, 3 read-only resources, 1 prompt, and 4 agent skills.
- **Zero Arbitrary Execution Default (`ADR-008`):** No `run_shell`, `eval_v_code`, or unrestricted
  `os.execute` tool is registered by default.
- **Hardware &amp; Cryptography Status:** CPU backends are verified in CI; GPU backends (`CUDA`,
  `Vulkan`, `OpenCL`) remain **`hardware-unverified`**; `vpqc` remains **`draft/unaudited`**
  pending independent cryptographic expert review (and its runtime secrets are never imported);
  `vsim` runs strictly in `DeploymentMode.simulation_only`.

## Architecture

```mermaid
flowchart LR
  Host[MCP Host / Coding Agent] -->|stdio or Streamable HTTP + Origin check| Server[science_mcp.server / vlib/mcp]
  Server --> Tools[science_mcp.tools: 7 Bounded Typed Tools]
  Server --> Resources[science_mcp.resources: Read-Only Matrix & ADRs]
  Server --> Skills[science_mcp.skills: Version-Aware SKILL.md]
  Tools --> VSL[vsl: la / ode]
  Tools --> VTL[vtl: tensors via vsciml]
  Tools --> VDL[vdl: read-only CSV/JSONL]
  Tools --> VQL[vql: statevector <= 14 / Clifford <= 100]
  Tools --> VSciML[vsciml: bounded 1D PINN]
  Tools --> VSim[vsim: simulation-only CartPole + PID]
  Tools -.->|metadata-only, zero key access| VPQC[vpqc: isolated TCB]
```

## Installation &amp; VPM Symlink Contract

Because V module identifiers disallow hyphens (`-`), `v.mod` declares `name: 'science_mcp'` while
the repository name is `science-mcp`. After installing, create the module symlink so
`import science_mcp.*` resolves cleanly:

```bash
v install https://github.com/vlang-science/science-mcp
ln -sfn ~/.vmodules/science-mcp ~/.vmodules/science_mcp
```

Pinned dependencies in `v.mod`: `vsl@v0.2.0-beta.6`, `vtl@v0.2.0-beta.6`, `vql@v0.3.0`,
`vdl@v0.1.0`, `vsciml@v0.1.0`, `vsim@v0.1.0`, and `langchainv@v0.2.0`.

## Packages &amp; Bounded Tools

| Package / Tool | Capabilities &amp; Hard Caps |
|---|---|
| `science_mcp.server` | Dual-stack `2025-11-25` &amp; `2026-07-28` MCP server (`vlib/mcp`), stdio + Streamable HTTP (`Origin` validation), `InProcessTransport` |
| `vsl_solve_linear` | Dense $Ax = b$ via `vsl.la.den_solve` (`1 <= N <= 256`, finite &amp; residual checks) |
| `vsl_ode_rk45` | Dormand-Prince adaptive RK45 (`harmonic`, `damped`, `exponential`, `max_steps <= 5000`) |
| `vdl_query_summary` | Read-only CSV/JSONL schema &amp; column summary inside `workspace_root` (`<= 1 MiB`, path-traversal &amp; symlink-escape rejected) |
| `vql_simulate_circuit` | `vql.sim` circuits (`statevector <= 14` qubits, Clifford `stabilizer <= 100` qubits, OOM-guarded) |
| `vsciml_pinn_1d` | Bounded 1D Poisson PINN via `vsciml.pinn.solve_poisson_1d` (`epochs <= 500`, `n_collocation <= 64`) |
| `vsim_step_sim` | Closed-loop `CartPole` + `PIDController` under `SafetyInterlock` (`simulation_only`, `steps <= 2000`) |
| `ecosystem_version_check` | Reads installed `v.mod` versions, compute maturity tiers, and `vpqc` expert-review gate status |
| `science_mcp.resources` | Read-only `vlang-science://ecosystem/matrix`, `vlang-science://adrs/index`, `vlang-science://backends/maturity` |
| `science_mcp.skills` | 4 version-aware reusable agent skills (`skills/*.md`) served via `skills/list` &amp; `skills/get` |

## Quick Start

```v
module main

import mcp
import os
import science_mcp.server

fn main() {
	mut srv := server.new_science_mcp_server(workspace_root: os.getwd()) or { panic(err) }
	mut client := srv.connect_in_process('quickstart-client', '0.1.0')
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

## Run as an MCP server

Build the standalone server entrypoint and point any MCP client at it:

```bash
v -prod -o science-mcp examples/stdio_server/main.v
./science-mcp --stdio            # MCP over stdio
./science-mcp --http 127.0.0.1:8080  # Streamable HTTP on loopback
```

Client configuration (stdio transport):

```json
{ "command": "science-mcp", "args": ["--stdio"] }
```

## Examples &amp; Benchmarks

- Runnable examples (`examples/`): `examples/stdio_server`, `examples/stdio_roundtrip`, `examples/http_origin_and_tools`,
  `examples/skills_and_resources`
- Single-core `-prod` benchmarks (`taskset -c 0`): [`benchmarks/RESULTS.md`](benchmarks/RESULTS.md)
  (`python3 benchmarks/run_benchmarks.py`)
- PNG logo asset: [`assets/science-mcp-logo.png`](assets/science-mcp-logo.png)

## Verification

```bash
./bin/test
./bin/test --prod
python3 tools/audit_public_docs.py --summary
node --test .github/danger/dangerfile.test.mjs
```

## License

MIT — see [`LICENSE`](LICENSE).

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
