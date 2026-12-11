---
name: vlang-science-ecosystem
description: Acyclic Vlang Science stack overview and workstation-safe verification.
---

# Vlang Science Ecosystem Skill (`science-mcp v0.1.0`)

## Package Graph & Versions

- `vsl` (`v0.2.0-beta.6`): BLAS/LAPACK, dense/sparse linear algebra, ODEs, stats, FFT, classical
  ML, and compute dispatch.
- `vtl` (`v0.2.0-beta.6`): N-dimensional `Tensor[T]`, autograd, neural networks (depends on `vsl`).
- `vql` (`v0.3.0`): Pure-V quantum circuits, statevector/density-matrix/stabilizer/MPS simulation,
  QIS, algorithms, QEC (`dependencies: []`).
- `vpqc` (`v0.4.0`): Isolated post-quantum cryptography (`dependencies: []`, `draft`/`unaudited`
  pending expert review gate).
- `vdl` (`v0.1.0`): Typed columnar `Series`, `DataFrame`, Arrow IPC, Parquet subset, lazy query
  engine, vector similarity.
- `vsciml` (`v0.1.0`): PINNs, Neural ODEs, Neural Operators (FNO/DeepONet), SINDy, UQ.
- `vsim` (`v0.1.0`): Physics, robotics, control (PID/LQR/MPC), RL
  (`DeploymentMode.simulation_only` default).
- `langchainv` (`v0.2.0`): Composable LLM chains, agents, memory, and `vlib/mcp` bridge
  (`dependencies: []`).
- `science-mcp` (`0.1.0`, module `science_mcp`): Bounded MCP server (`vlib/mcp` `2025-11-25` &
  `2026-07-28`) with zero default arbitrary code execution.

## Safety & Verification Rules

- Invoke `v` from `$VMODULES` parent using `VJOBS=1 -no-parallel -cc gcc` under `flock` +
  `systemd-run` (`MemoryMax=2G`, `MemorySwapMax=0`).
- Always keep `ln -sfn ~/.vmodules/science-mcp ~/.vmodules/science_mcp` so `import science_mcp.*`
  resolves cleanly.
- Never assume CUDA/Vulkan/OpenCL backends are hardware-verified; default CPU execution is the
  verified reference tier.
