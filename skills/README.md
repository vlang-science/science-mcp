# Vlang Science Agent Skills (`skills/`)

This directory provides version-aware reusable agent skills for the Vlang Science ecosystem,
served both as static Markdown guides and programmatically over MCP (`enable_skills: true`,
`skills/list`, `skills/get`, `resources/read`).

| Skill | URI | Focus |
|---|---|---|
| [`vlang-science-ecosystem.md`](./vlang-science-ecosystem.md) | `skill://vlang-science/vlang-science-ecosystem/SKILL.md` | Package DAG, versions, and workstation-safe rules |
| [`vsl-vtl-numerical.md`](./vsl-vtl-numerical.md) | `skill://vlang-science/vsl-vtl-numerical/SKILL.md` | Bounded `vsl` linear/ODE solvers and `vdl` read-only queries |
| [`vql-vpqc-quantum-crypto.md`](./vql-vpqc-quantum-crypto.md) | `skill://vlang-science/vql-vpqc-quantum-crypto/SKILL.md` | `vql` qubit/OOM caps and `vpqc` isolation boundary |
| [`vsciml-vsim-bounded-tools.md`](./vsciml-vsim-bounded-tools.md) | `skill://vlang-science/vsciml-vsim-bounded-tools/SKILL.md` | `vsciml` 1D PINN and `vsim` simulation-only stepping |
