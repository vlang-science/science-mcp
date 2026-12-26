---
name: vdl-data-sketches
description: Workspace-confined VDL tabular analytics, LazyFrame plans, and streaming sketches.
---

# VDL DataFrame & Sketches Skill (`vdl v0.1.0`)

## Bounded MCP Tools

- `vdl_query_summary`: Read-only CSV, JSONL, and Parquet schema and column statistics strictly
  inside `workspace_root`.
- `vdl_filter_aggregate`: LazyFrame `filter`, `group_by_agg`, and `explain()` plan inspection
  via `vdl.lazy`.
- `vdl_profile_sketches`: Approximate cardinality (`x.sketches.HyperLogLog`), heavy hitters
  (`x.sketches.SpaceSaving`), and frequency estimation (`x.sketches.CountMin`).

## Security

- Every file path passes `validate_workspace_path`, rejecting `..`, absolute paths, URL-encoded
  traversals, and symlink escapes.
