# Contributing to Science MCP

Thank you for contributing to `vlang-science/science-mcp`! Please read [`AGENTS.md`](AGENTS.md),
[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md), and
[`docs/SECURITY_TOOL_BOUNDARIES.md`](docs/SECURITY_TOOL_BOUNDARIES.md) before opening a PR.

## Step 0: Issue-First Policy (Danger.js Gate)

Every pull request must reference an existing GitHub issue using a linking keyword outside HTML
comments in the PR description (for example `Closes #12`, `Fixes #12`, or `Refs #12`). PRs opened
without a linked issue are automatically closed by `.github/workflows/danger.yml`.

## Step 1: Module Placement & Security Boundaries

- Place code strictly within existing packages (`server/`, `tools/`, `resources/`, `skills/`).
- Every tool MUST enforce JSON Schema validation, explicit resource/dimension caps, and zero
  arbitrary shell/code execution (`ADR-008`).
- Reuse V `0.5.3` `vlib/mcp` and upstream `vlang-science` libraries instead of duplicating solvers.

## Step 2: Local Development & Verification

1. Ensure dependencies (`vsl`, `vtl`, `vql`, `vdl`, `vsciml`, `vsim`, `langchainv`) are installed
   in `$HOME/.vmodules/` and `ln -sfn ~/.vmodules/science-mcp ~/.vmodules/science_mcp` exists.
2. Check `pgrep -a -x v || true` and run V commands from `~/.vmodules/` under `flock` and
   `systemd-run`:

```bash
flock /tmp/vlang_science_v.lock systemd-run --user --scope --quiet \
  -p MemoryMax=2G -p MemorySwapMax=0 -p CPUQuota=150% \
  /usr/bin/env VJOBS=1 v -no-parallel -cc gcc fmt -verify ./science_mcp
flock /tmp/vlang_science_v.lock systemd-run --user --scope --quiet \
  -p MemoryMax=2G -p MemorySwapMax=0 -p CPUQuota=150% \
  /usr/bin/env VJOBS=1 v -no-parallel -cc gcc check-md -hide-warnings ./science_mcp
python3 science-mcp/tools/audit_public_docs.py --root science-mcp --summary
node --test science-mcp/.github/danger/dangerfile.test.mjs
./science-mcp/bin/test
./science-mcp/bin/test --prod
```

## Step 3: Coding Standards

- Document 100% of public declarations (`missing_public_docs=0`).
- Never use chained `or { return }` inside tests (`*_test.v`).
- Include negative security tests whenever adding or modifying tool inputs or path handling.
