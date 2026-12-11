## Linked Issue
<!--
Required by Danger.js: a closing/reference keyword followed by the issue, on its own line.
Accepted: Closes|Fixes|Resolves|Refs|Part of + #123, owner/repo#123, or a full issue URL.
A bare #123 or a PR number in the title does not count. Text in HTML comments is ignored.
-->
Closes #

## Summary
<!-- Describe what this PR changes and why. -->

## Architecture & Security Boundaries
- [ ] Changes fit into canonical packages documented in `AGENTS.md` and `docs/ARCHITECTURE.md`.
- [ ] `v.mod` preserves acyclic ecosystem dependencies and `name: 'science_mcp'`.
- [ ] Zero arbitrary shell/code execution tools (`run_shell`, `eval_v_code`, etc.) by default.
- [ ] Tool inputs enforce JSON Schema checks, resource caps, and path-traversal rejection.

## Verification Checklist
- [ ] `v fmt -verify` passes on changed `.v` files
- [ ] `python3 tools/audit_public_docs.py --summary` reports `missing_public_docs=0`
- [ ] Sequential package tests (`./bin/test`) pass locally (default and `--prod`)
- [ ] `v check-md -hide-warnings` passes on modified Markdown files
- [ ] `node --test .github/danger/dangerfile.test.mjs` passes
