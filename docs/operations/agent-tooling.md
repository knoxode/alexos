# Agent tooling

OpenCode is installed by `modules/editor/opencode`. MCP servers are **not**
registered globally. Each repository declares the servers it needs in its own
`.opencode/opencode.json`, so a project that does not need a server never pays
for its tool definitions.

## Why project-scoped

MCP tool definitions are loaded on every turn. A global GitHub server (46 tools)
costs roughly 19k tokens before the agent does anything, and a global NixOS
server in an unrelated TypeScript project is pure overhead. The active servers
should follow the repository, not the user.

Use the CLI + a skill when one already exists: `gh` for GitHub, `git` for local
history, `nix` for evaluation. Add an MCP server when the agent needs a typed,
authenticated, or stateful interface that the shell cannot provide.

## This repository

`.opencode/opencode.json` enables:

| Server | Why |
|---|---|
| `mcp-nixos` | Live package/option truth for NixOS, Home Manager, nvf, Noogle, and FlakeHub. Two tools, about 1k tokens. |
| `nix-agent` | Build, diff, eval, locate, and check. Runs without activation. |

Both binaries are on the wrapped OpenCode `PATH` via `runtimePkgs` in
`modules/editor/opencode/opencode.nix`.

`nix-agent` privileged automation stays **off**. `switch` and rollback fail
with a privilege error until a human authenticates, which matches the rule in
`AGENTS.md` that activation is human-only.

## Evaluation (2026-12-08)

Trial on `reuby` with OpenCode 2.4.1 using the project config above.

| Server | Tested | Result |
|---|---|---|
| `mcp-nixos` 3.0.2 | `initialize`/`tools/list`, package lookup, Home Manager option search | Serves `nix` and `nix_versions`; returned live package and option results in one call |
| `nix-agent` 0.15.0 | `eval_config`, `locate_option` | `eval_config("networking.hostName")` returned `reuby` for `#reuby`; with the project's `NIX_AGENT_FLAKE` it resolves the current host without a URI; `locate_option` only covers NixOS options, not Home Manager ones |

Both are accepted. `mcp-nixos` carries package/option lookup; `nix-agent`
stays for evaluation and build diagnostics. Nothing is registered globally.

`NIX_AGENT_FLAKE` is set to `{env:HOME}/alexos` in `.opencode/opencode.json`,
so `nix-agent` resolves this checkout on every host without an explicit
`flake_uri`. Override it for a project cloned somewhere else.

Operational note: the wrappers put these binaries on OpenCode's `PATH`, but a
running process only picks that up after a restart. If the `nixos` server
reports `NotFound: ChildProcess.spawn (mcp-nixos)` just after a rebuild,
restart OpenCode; the package and wrapper are already correct.

## Adding a server to a project

Create `.opencode/opencode.json` in that repository:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "mcp": {
    "servers": {
      "example": {
        "type": "local",
        "command": ["example-mcp"],
        "environment": { "EXAMPLE_TOKEN": "{env:EXAMPLE_TOKEN}" }
      }
    }
  }
}
```

Keep secrets in the environment or a secret manager, never in the file. Use
`"disabled": true` to commit a server without connecting it. Prefer a skill for
runbooks and house rules; use MCP only for access.
