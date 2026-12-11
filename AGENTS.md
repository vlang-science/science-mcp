# AGENTS.md — Maintainer & AI Agent Guide for `vlang-science/science-mcp`

This file is the canonical operational contract for human maintainers and AI coding agents working
on `vlang-science/science-mcp`. Read it together with
[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md),
[`docs/SECURITY_TOOL_BOUNDARIES.md`](docs/SECURITY_TOOL_BOUNDARIES.md),
[`ROADMAP.md`](ROADMAP.md), and [`MAINTAINERS.md`](MAINTAINERS.md) before modifying code.

---

## 1. Purpose and Ecosystem Boundary

`science-mcp` (`v.mod`: `name: 'science_mcp'`, `version: '0.1.0'`,
`repo_url: 'https://github.com/vlang-science/science-mcp'`) is the **Model Context Protocol (MCP)
server and reusable Agent Skills distribution** for the Vlang Science ecosystem.

- **V Module Symlink Contract (`ADR-008`):** Because V identifiers disallow hyphens, clones at
  `~/.vmodules/science-mcp` MUST maintain `ln -sfn ~/.vmodules/science-mcp ~/.vmodules/science_mcp`
  so `import science_mcp.server`, `import science_mcp.tools`, `import science_mcp.resources`, and
  `import science_mcp.skills` resolve cleanly.
- **Dependencies:** Pins `vsl@v0.2.0-beta.6`, `vtl@v0.2.0-beta.6`, `vql@v0.3.0`, `vdl@v0.1.0`,
  `vsciml@v0.1.0`, `vsim@v0.1.0`, and `langchainv@v0.2.0`.
- **Zero Circularity:** None of the 7 upstream dependencies may import `science_mcp`.
- **VPQC Isolation (`ADR-004`):** `science-mcp` NEVER depends on `vpqc` internals or exposes
  cryptographic keys; it only inspects read-only `v.mod` metadata and reports `vpqc` expert-review
  gate status.

---

## 2. Repository and Module Map

| Path | Responsibility | Notes |
|---|---|---|
| `server/` | Dual-stack `vlib/mcp` (`2025-11-25` & `2026-07-28`) stdio + Streamable HTTP server with `Origin` validation & `InProcessTransport` | `science_mcp.server` |
| `tools/` | Bounded, typed MCP tools (`vsl_solve_linear`, `vsl_ode_rk45`, `vdl_query_summary`, `vql_simulate_circuit`, `vsciml_pinn_1d`, `vsim_step_sim`, `ecosystem_version_check`), `ToolPolicy`, `langchainv` adapter, plus `audit_public_docs.py` | Zero arbitrary exec default |
| `resources/` | Read-only MCP resources (`vlang-science://ecosystem/matrix`, `vlang-science://adrs/index`, `vlang-science://backends/maturity`) & prompt | `science_mcp.resources` |
| `skills/` | Version-aware agent skills (`skills.v` + `skills/*.md`) served via `enable_skills` | `science_mcp.skills` |
| `examples/` | 3+ standalone runnable `main.v` programs + `examples/README.md` | Compiled & run by `bin/test` |
| `benchmarks/` | Reproducible `-prod` single-core (`taskset -c 0`) MCP dispatch benchmarks vs Python | Warm-up outside timing |
| `docs/` | `ARCHITECTURE.md`, `SECURITY_TOOL_BOUNDARIES.md`, `adr/ADR-001-science-mcp-bounded-tools.md` | Safety & DAG contracts |
| `assets/` | `science-mcp-logo.svg` & `science-mcp-logo.png` (`512x512` transparent) | Official brand assets |
| `bin/`, `.github/` | Sequential `bin/test`, Danger.js (`knownTopLevelDirs`), CI/V-Lint/MegaLinter workflows | Governance parity |

Do **not** introduce new top-level directories or `*/v.mod` submodules without updating this map,
`docs/ARCHITECTURE.md`, and `knownTopLevelDirs` in `.github/danger/danger-core.mjs`.

---

## 3. Coding, Documentation & Hard Safety Contracts

- **Zero Arbitrary Code Execution Default:** NEVER register `run_shell`, `eval_v_code`,
  `os_execute`, or unrestricted command execution tools by default.
- **Strict Path & Bounds Validation:** Reject path traversal (`..`, symlinks escaping
  `workspace_root`, NUL bytes, encoded traversal) and oversized inputs (`N > 256`, `n_qubits > 14`
  statevector / `> 100` Clifford, `steps > 2000`, `epochs > 500`) with explicit V `!` errors.
- **Public Docs (`missing_public_docs=0`):** Every `pub fn`, `pub struct`, `pub enum`, `pub type`,
  `pub interface`, and `pub const` MUST have an immediate `//` doc comment.
- **No Dead Assertions:** Never use `or { return }` to swallow test failures in `*_test.v`!

---

## 4. Verification Commands (Workstation Safe)

Check `pgrep -a -x v || true` before invoking V, and run from `~/.vmodules/` under `flock` and
`systemd-run` (`MemoryMax=2G`, `MemorySwapMax=0`, `CPUQuota=150%`, `VJOBS=1`):

```bash
./science-mcp/bin/test
./science-mcp/bin/test --prod
python3 science-mcp/tools/audit_public_docs.py --root science-mcp --summary
node --test science-mcp/.github/danger/dangerfile.test.mjs
python3 science-mcp/benchmarks/run_benchmarks.py
```

Every pull request MUST link an existing GitHub issue (`Closes #<n>` / `Refs #<n>` outside HTML
comments) to satisfy `.github/workflows/danger.yml`.
