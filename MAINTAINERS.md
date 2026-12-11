# Maintainers & Maintenance Model

This document defines the ownership, triage/review SLA, release cadence, and CI cost model for
`vlang-science/science-mcp`.

## Ownership & Governance

- **Organization:** [Vlang Science](https://github.com/vlang-science)
- **Primary Module:** `science_mcp` (`vlang-science/science-mcp`: native `vlib/mcp` server,
  bounded scientific tools, read-only resources, and version-aware agent skills)
- **Maintainer Team:** `@vlang-science/maintainers` (lead: `@ulises-jeremias`)

## Triage & Review SLA

| Activity | Target SLA | Notes |
|---|---|---|
| Security / tool-boundary bypass reports | 48 hours initial acknowledgment | Private advisory workflow (`SECURITY.md`) |
| Bug reports & regression issues | 5 business days | Must include minimal V or JSON-RPC reproduction |
| Pull request first review | 7 business days | PRs must link a discussed issue (`Closes`/`Refs #n`) |
| Dependency / V toolchain bumps | 14 days | Verified against full sequential `bin/test` |

## Release Cadence

- **Versioning:** Independent Semantic Versioning (`v0.1.0`, `v0.2.0`, ...).
- **Dependencies:** `science-mcp` pins `vsl@v0.2.0-beta.6`, `vtl@v0.2.0-beta.6`, `vql@v0.3.0`,
  `vdl@v0.1.0`, `vsciml@v0.1.0`, `vsim@v0.1.0`, and `langchainv@v0.2.0`.
- **CI Cost Model:** Runs on standard `ubuntu-24.04` / `ubuntu-latest` hosted runners via
  sequential single-package `bin/test` (`VJOBS=1`) with path/concurrency controls.
