# Agent Instructions — alexos

## Purpose
Maintain and simplify this multi-host NixOS flake. Prioritize correctness, readability, declarative configuration, maintainability. Prefer removing config over adding abstractions.

## Task tracking
Work is tracked in the **nixos-config** project:
<https://github.com/users/knoxode/projects/5>.

- Read the board before starting an open-ended task; pick `agent-ready` Todo
  items (or what you were asked to do), set them to In Progress, and move them
  to Done when the change lands.
- File follow-up work as an issue, not as a chat-only TODO or a code comment.
- Use the `needs-approval` label when a change needs the working developer's
  sign-off before it is applied to hosts.
- The cross-repo board is <https://github.com/users/knoxode/projects/1>.
- Before changing or deploying a homelab stack, read the stack risk tiers in
  `knoxode/homelab-ag/AGENTS.md`; Tier A changes need `needs-approval`.

## Work order

Pick work from the board in this order:

1. **Priority** first: P0 → P1 → P2.
2. **Effort** second, smallest first: S → M → L.
3. An explicit request from the working developer overrides this order.

One branch and one PR per coherent change set; do not split work solely
because it is small.


## Repository Context
- **System:** NixOS flakes, no Home Manager
- **Desktop:** Hyprland (Wayland)
- **Editor:** Neovim via nvf/mnw
- **Shell:** Zsh
- **Hosts:** reuby, node, nomad (different effective settings)
- **Root:** `flake.nix`, `flake.lock`

**Read [`docs/nix-style.md`](docs/nix-style.md) before writing any Nix.** It says where
things go and what a file looks like.

Every `.nix` under `modules/` is a flake-parts module loaded by import-tree and
adds to `flake.modules.nixos.<bundle>`, `flake.wrappers.<program>`, or both.
`<bundle>` is `common` (every host), or `desktop` or
`gaming` for the hosts that import it in `modules/hosts/<name>/default.nix`. What only
some machines need gets a name of its own (`gpu-intel`, `razer`, `secure-boot`), which a
host imports the same way. Any other name loads nowhere and nothing warns, so check the
spelling. `modules/flake/hosts.nix` builds the hosts.
Files that must not be loaded as modules (plain data, `callPackage` files) are
`_`-prefixed or live in `packages/`.
`modules/` is grouped by domain: `base`, `hardware` (`boot/`, `devices/`, `gpu/`), `network`, `desktop`,
`shell`, `editor`, `gaming`, `homelab`, `secrets`, `users`, `options`, `hosts`,
`flake`; `hyprland/` and `home/hermes/` keep their paths.
Accounts are `alexos.users.<name>`, each defined in `modules/users/<name>/` as
`nixos.user-<name>`; hosts import the accounts they carry, and `alexos.owner` is
the one with `owner = true`. Do not hard-code user names: use `config.alexos.owner`.

Shared or per account:
- `environment.*`, `programs.*` and `wrappers.*` apply to every account and root (the shells, tmux, themes).
- `alexos.users.<name>.*` applies to one: `packages`, `files` (links in the home,
  `modules/users/files.nix`), `neovim`, `firefox`, and `wrappers.<program>` with an
  `enable` and the program's settings, set in `modules/users/<name>/features.nix`.
- A program's config goes in `flake.wrappers.<program>`, not in the home
  (`docs/architecture/wrappers.md`). Hyprland is the exception: it reloads live.
- A module gives every account something by extending the `alexos.users` submodule
  (see `modules/desktop/noctalia/main.nix`), and only the owner with `lib.mkIf config.owner` in it.

## Working Principles
- Smallest change that satisfies the request
- Prefer native/upstream options over custom ones
- Prefer upstream defaults over reproducing them
- Preserve intentional customizations
- Follow existing conventions; avoid unnecessary helpers/abstractions
- No unrelated file modifications
- Never modify `flake.lock`, update inputs, or commit unless explicitly requested

## Investigation
- Inspect relevant files/imports before editing
- Targeted searches > broad exploration
- Check effective option values when merging/conditionals matter
- Prefer pinned sources and local module definitions
- Consult upstream docs when necessary, not speculatively
- Stop once sufficient evidence exists

## Validation
**Use the cheapest meaningful validation:**

| Change Type | Validation |
|-------------|------------|
| Formatting | Check formatting only |
| Application settings | Evaluate affected option |
| Module changes | Evaluate affected host config |
| Shared modules | Validate representative affected hosts |
| System integration | Build only when eval insufficient |

**Targeted eval (context-dependent — not always needed):**
```sh
nix eval '.#nixosConfigurations.<host>.config.<option>'
nix eval '.#nixosConfigurations.<host>.config.alexos.users.<user>.<option>'
```
Use actual host/user names. Add `--json` for structured values.

**Constraints:**
- Targeted `nix eval` > broad checks/builds (but skip for pure Lua/config changes that don't affect Nix eval, e.g. Hyprland Lua binds)
- No activation commands (`nixos-rebuild switch`, etc.) unless requested
- No interactive apps or dependency updates
- Timeouts for blocking commands; investigate failures before retry
- Don't repeat successful checks unless invalidated
- Successful eval ≠ successful build/runtime

## Git Workflow
1. **Branch & commit** changes on a feature branch
2. **Push** to origin
3. **Open PR** with `gh` and arm auto-merge
4. **Let gates decide** — required checks: `Evaluate gate`; `Build gate` for lock updates
5. **Watch the merge** — after arming auto-merge, watch through merge and the resulting CI/deploy, then verify the deployed state before starting overlapping work

```sh
# Push branch
git push -u origin <branch>

# Open PR and arm squash auto-merge (gh uses GraphQL internally)
gh pr create --fill
gh pr merge --auto --squash
```

**Merge notes:**
- Batch related fixes into one branch and one PR; add commits to the open branch instead of opening a new PR per small change. Split only when the changes are independently revertible/reviewable. This keeps the CI/build matrix to one run.
- Use `gh` for interactive PR work; it is authenticated as `knoxode` via `~/.config/gh/hosts.yml`.
- Sync merge only when checks are green: `gh pr merge --squash`
- Skipped checks (config PRs) = satisfied; cancelled/failed ≠ satisfied
- Token: fine-grained PAT (Contents RW + PRs RW, no admin), at `/run/secrets/github/token` (0400). CI/scripts that cannot use the `gh` login can pass it per call (`GH_TOKEN=$(cat /run/secrets/github/token) gh ...`); never export/print/commit it. Rotate on 401 via `sops secrets/secrets.yaml` + rebuild.

## Completion
- Stop once change is implemented and validated
- No scope expansion or speculative cleanup
- If blocked/uncertain → report, don't guess
- Report changes, modified files, validation results, unresolved issues concisely

## Documentation Reference
See `docs/` for details:

| Area | Document |
|------|----------|
| Keybindings (all layers) | `docs/keybindings/README.md` |
| Cross-layer conflicts | `docs/keybindings/conflicts.md` |
| Hyprland architecture | `docs/architecture/hyprland.md` |
| How to write Nix here | `docs/nix-style.md` |
| Wrapped programs | `docs/architecture/wrappers.md` |
| Troubleshooting builds | `docs/operations/troubleshooting.md` |
| Secrets management | `docs/operations/secrets.md` |
| Oxford University VPN | `docs/operations/oxford-vpn.md` |
| CI / GitHub Actions | `docs/operations/ci.md` |
| Ghostty config dump | `docs/reference/ghostty-config.md` |
| Noctalia settings | `modules/desktop/noctalia/settings.nix` |
| nvf modules enabled | `modules/editor/nvf/vim/settings.nix` |

### When Modifying Keybindings
1. Check `docs/keybindings/conflicts.md` for existing conflicts
2. Verify current bindings in each config file
3. Test at runtime: `ghostty +list-keybinds`, `hyprctl binds`, `:map` in Neovim
4. Check upstream docs (don't rely on existing config):
   - Hyprland: <https://wiki.hypr.land> + <https://alejandrominaya.github.io/hyprland-lua-docs/>
   - Ghostty: <https://ghostty.org/docs/config/reference>
   - nvf: <https://nvf.notashelf.dev/options.html>
   - nixpkgs: <https://search.nixos.org/options>
5. Update `docs/keybindings/conflicts.md` if conflicts change