# Specs and design notes

How things work and why. When these disagree with the code, the code wins. Work in flight lives in T3 threads, PRs and GitHub Issues, not here.

| File | What |
|---|---|
| `../ROADMAP.md` | Direction: what and why |
| `architecture.md` | The target: CofreKit objects own the game's files, Air is only the engine |
| `ideal-engine.md` | Minecraft 26.2+ engine design: Metal and Vulkan, JVM, targets |
| `compatibility.md`, `known-mods.md`, `recommended-versions.md` | Computed mod/renderer compatibility and the known problems |
| `input.md`, `touch-controls.md`, `touch-bedrock.md` | Game input and Bedrock-style touch |
| `servers.md`, `server-join/` | Servers pane; one-tap server join (spec, schema, signed examples, validator) |
| `rich-mod-pages.md`, `design/` | Mod page and row design |
| `auto-triage.md` | Report-to-PR triage design (not built) |
| `UPSTREAM_STRATEGY.md`, `TESTING.md` | Upstream tracking; simulator and device test method |
| `reviews/` | Evidence for Metal mods, Cofre Metallum and renderer benchmarks |

Design sources are in `../design/`.
