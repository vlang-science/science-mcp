---
name: llama-gguf-local-llm
description: Safe bounded GGUF inspection and quantization/KV-cache memory budgeting.
---

# llama.v & GGUF Skill (`science-mcp v0.2.0`)

## Bounded MCP Tools

- `llama_inspect_gguf`: Pure-V bounded GGUF v2/v3 binary header, KV metadata, and tensor
  quantization inspector strictly confined to `workspace_root`.
- `llama_memory_budget`: Estimates model weights, GQA KV-cache, and activation memory across
  `f16`, `bf16`, `q8_0`, `q6_k`, `q5_k`, `q4_k_m`, `q4_0`, `q3_k`, and `q2_k`.

## Bounds

- Header reads are strictly capped at `max_gguf_header_bytes` (default 4 MiB) so large multi-GB
  weight files are never loaded into memory.
