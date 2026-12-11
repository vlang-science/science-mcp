# Security Policy

## Supported Versions

Security fixes target the latest release and the `main` branch of `vlang-science/science-mcp`.

## Hard Tool Safety Contract (`ADR-008`)

`science-mcp` is designed so AI coding agents can invoke scientific computing tools without
exposing host shell or arbitrary code execution:

1. **Zero Arbitrary Execution Default:** No `run_shell`, `eval_v_code`, `os_execute`, or
   unrestricted command execution tool is registered by default.
2. **Strict Path Traversal Protection:** `vdl_query_summary` canonicalizes paths with
   `os.real_path`, rejects `..`, NUL bytes, backslashes, URL-encoded traversal sequences,
   absolute/home paths, and symlinks escaping `workspace_root`, and caps file sizes (`1 MiB`).
3. **Bounded Compute & Memory Caps:** `vsl_solve_linear` (`N <= 256`), `vsl_ode_rk45`
   (`max_steps <= 5000`), `vql_simulate_circuit` (`n_qubits <= 14` statevector / `<= 100`
   Clifford), `vsciml_pinn_1d` (`epochs <= 500`), and `vsim_step_sim`
   (`DeploymentMode.simulation_only`, `steps <= 2000`) enforce explicit JSON Schema validation and
   bounds before allocation.
4. **Loopback Streamable HTTP Origin Protection:** `vlib/mcp` rejects disallowed `Origin` headers
   with HTTP `403` to prevent DNS-rebinding attacks.
5. **VPQC Isolation:** `science-mcp` never imports `vpqc` runtime secrets or private keys; it only
   surfaces read-only version and expert-review gate status.

## Reporting a Vulnerability

Please report suspected vulnerabilities (including path-traversal bypasses, resource-cap bypasses,
Origin validation bypasses, or unexpected execution surfaces) via GitHub's Private Vulnerability
Reporting feature at `https://github.com/vlang-science/science-mcp/security/advisories/new` rather
than in public issues or pull requests.

Maintainers acknowledge private reports within 48 hours and publish coordinated fixes with
negative regression tests.
