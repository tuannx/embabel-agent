# Fork-only customizations (tuannx/embabel-agent)

These assets are maintained on the private fork only. Do **not** open pull requests
against `embabel/embabel-agent` for them.

| Path | Purpose |
|------|---------|
| `.github/workflows/arcade-agent-analysis.yml` | CI architecture analysis via arcade-agent 0.4.2 |
| `.cursor/rules/arcade-architecture.mdc` | Cursor rule for MCP architecture checks |
| `scripts/sync-upstream.sh` | Upstream sync (rebases fork-only commits onto `upstream/main`) |
| `.gitignore` (arcade-agent section) | Local analysis output exclusions |
| `embabel-agent-api/src/frayTest/**` | Opt-in Fray controlled-concurrency harness for `AgenticEventListenerToolsStats` (fork PR #11) |
| `embabel-agent-api/src/vmlensTest/**`, `embabel-agent-api/pom.xml` (`-Pvmlens`) | Opt-in vmlens data-race harness and positive control (fork PR #12) |

`scripts/sync-upstream.sh` rebases these fork-only commits cleanly onto `upstream/main` after each upstream sync.
