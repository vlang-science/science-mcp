#!/usr/bin/env python3
"""Run Science MCP -prod single-core benchmark with Python JSON-RPC baseline."""

from __future__ import annotations

import json
import os
import subprocess
import tempfile
import time
from pathlib import Path


def run_python_jsonrpc_baseline(iters: int = 500) -> dict[str, float]:
    sample_tools = {
        "jsonrpc": "2.0",
        "id": 1,
        "result": {
            "tools": [
                {"name": name, "inputSchema": {"type": "object"}}
                for name in (
                    "vsl_solve_linear",
                    "vsl_ode_rk45",
                    "vdl_query_summary",
                    "vql_simulate_circuit",
                    "vsciml_pinn_1d",
                    "vsim_step_sim",
                    "ecosystem_version_check",
                )
            ]
        },
    }
    req_raw = '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}'
    for _ in range(10):
        _ = json.dumps(sample_tools)
        _ = json.loads(req_raw)

    t0 = time.perf_counter()
    for _ in range(iters):
        msg = json.loads(req_raw)
        if msg["method"] == "tools/list":
            _ = json.dumps(sample_tools)
    us = ((time.perf_counter() - t0) * 1e6) / iters
    return {"python_jsonrpc_tools_list_us": us}


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    vmodules_dir = repo_root.parent
    bench_src = repo_root / "benchmarks" / "science_mcp_bench.v"
    vmodules_env = os.environ.get("VMODULES", str(vmodules_dir))

    with tempfile.TemporaryDirectory() as tmp:
        bin_path = Path(tmp) / "science_mcp_bench"
        cmd_build = [
            "flock",
            "/tmp/vlang_science_v.lock",
            "systemd-run",
            "--user",
            "--scope",
            "--quiet",
            "-p",
            "MemoryMax=2G",
            "-p",
            "MemorySwapMax=0",
            "-p",
            "CPUQuota=150%",
            "/usr/bin/env",
            "VJOBS=1",
            f"VMODULES={vmodules_env}",
            "v",
            "-no-parallel",
            "-cc",
            "gcc",
            "-prod",
            "-cflags",
            "-fno-lto",
            "-o",
            str(bin_path),
            str(bench_src),
        ]
        if os.environ.get("CI") == "true":
            cmd_build = [
                "v",
                "-no-parallel",
                "-cc",
                "gcc",
                "-prod",
                "-cflags",
                "-fno-lto",
                "-o",
                str(bin_path),
                str(bench_src),
            ]
        subprocess.run(cmd_build, cwd=vmodules_dir, check=True)
        out = subprocess.check_output(
            ["taskset", "-c", "0", str(bin_path)],
            text=True,
        )
        print(out.strip())

    py_res = run_python_jsonrpc_baseline()
    for k, v in py_res.items():
        print(f"{k}={v:.3f}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
