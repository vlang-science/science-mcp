---
name: langchainv-agents-evals
description: Deterministic LangChainV prompts, LSH deduplication, evals, and OTLP telemetry.
---

# LangChainV Skill (`langchainv v0.2.0`)

## Bounded MCP Tools

- `langchainv_render_prompt`: Validates variables and renders `StringTemplate` prompts while
  redacting secret-like values through `x.secret.new`.
- `langchainv_dedup_similarity`: Near-duplicate detection and pairwise SimHash/MinHash Jaccard
  scoring via `vlib/x/lsh`.
- `langchainv_eval_trace`: Exact-match, trajectory, and budget evaluation grading
  (`langchainv.evals`) plus secret-redacted OTLP trace span aggregation (`langchainv.telemetry`).
