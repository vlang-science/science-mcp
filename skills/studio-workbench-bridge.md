---
name: studio-workbench-bridge
description: Vlang Science Studio notebook/DAG bridge and WCAG 2.2 AA MCP Apps integration.
---

# Studio Workbench Bridge Skill (`science-mcp v0.2.0`)

## Bounded MCP Tools

- `studio_notebook_inspect`: Validates `.vnb.json` and `.ipynb` schemas, DAG acyclicity,
  topological order, and cell summaries.
- `studio_pipeline_validate`: Validates visual pipeline DAGs, maps nodes to verified Science MCP
  tools, and emits topological execution stages.
- `studio_template_catalog`: Lists curated starter notebook and pipeline templates across all
  10 Vlang Science domains.

## Embedded MCP Apps

- Serves 10 self-contained, zero-CDN, WCAG 2.2 AA HTML+SVG interactive views under
  `ui://vlang-science/*` with strict `UiCsp`.
