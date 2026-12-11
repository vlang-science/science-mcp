# Science MCP Architecture

This document defines the architecture, ecosystem DAG placement, protocol support, and module
boundaries of `vlang-science/science-mcp` (`ADR-001`, `ADR-008`, `science-mcp/ADR-001`).

---

## 1. Ecosystem DAG Placement

`science-mcp` sits at the agent-interoperability layer on top of the Vlang Science libraries and
`vlib/mcp`:

```text
               V 0.5.3 Stdlib (mcp, net.http, json2, os, crypto.sha256)
                  │
      ┌───────────┼───────────┬───────────┬───────────┬───────────┐
      ▼           ▼           ▼           ▼           ▼           ▼
    vsl         vql         vdl      langchainv     [vpqc: metadata-only]
      │           │           │           │
      ▼           │           │           │
    vtl ──────────┼───────────┼───────────┘
      │           │           │
      ├──► vsciml ┤           │
      └──► vsim ──┤           │
                  ▼           ▼
          vlang-science/science-mcp (v.mod name: science_mcp)
     ┌──────────┬──────────┬──────────┬──────────┐
     │          │          │          │          │
   server/    tools/   resources/  skills/   examples/
```

---

## 2. Protocol Support (`vlib/mcp`)

`science_mcp.server` wraps V `0.5.3` `vlib/mcp`:
- **`2025-11-25` (default stateful):** Full `initialize` / `notifications/initialized` handshake,
  `MCP-Session-Id` lifecycle, SSE or JSON responses.
- **`2026-07-28` (stateless):** `server/discover`, per-request `_meta` protocol state, and HTTP
  `Mcp-Method` / `Mcp-Name` headers.
- **Transports:**
  - `serve_stdio()`: Newline-delimited JSON-RPC over stdin/stdout (16 MiB frame guard).
  - `serve_http(addr)` / `handle_http_request(req)`: Streamable HTTP with built-in `Origin`
    header DNS-rebinding protection (loopback-only by default; HTTP `403` on untrusted origins).
  - `InProcessTransport`: Zero-socket deterministic transport for unit tests, examples, and
    benchmarks.

---

## 3. Package Responsibilities

- `science_mcp.server`: Server construction, transport wiring, safety registration assertion.
- `science_mcp.tools`: `ToolPolicy`, path canonicalization, JSON Schema input checks, 7 bounded
  scientific tools, and `BoundedLangChainTool` (`langchainv.tools.Tool`) export.
- `science_mcp.resources`: Version-aware read-only MCP resources
  (`vlang-science://ecosystem/matrix`, `vlang-science://adrs/index`,
  `vlang-science://backends/maturity`) and `science-workflow-plan` prompt.
- `science_mcp.skills`: Reusable version-aware agent skills (`skills.v` + `skills/*.md`) served
  over `skills/list` and `skills/get` (`enable_skills: true`).
