# CI / GitHub Actions

**See also**: `README.md` for the overview; this file is the detailed reference for `.github/workflows/check.yml` and `.github/workflows/update-flake.yml`.

---

## Workflow: `CI — Evaluate & Build Hosts` (`.github/workflows/check.yml`)

Runs on PRs into `main` (other bases are not gated), pushes to `main`, a
schedule, and manual dispatch.

### Jobs

| Job | Runs On | Proves |
|-----|---------|--------|
| `Lint` | Every PR and push | Alejandra, shellcheck, and deadnix |
| `Evaluate <host>` ×3 | Config-only PRs/merges and the scheduled run (no build) | Config evaluates for reuby, node, nomad |
| `Hyprland tests` | PRs/merges touching `modules/hyprland/**`, `scripts/preflight.sh` or `check.yml`, + manual dispatch | The module's Lua and Luau suites (`modules/hyprland/tests/run.sh`); skipped on lock-only PRs |
| `Evaluate gate` | Always (aggregate) | Required check; passes on a successful eval matrix, or on a successful build when builds run, and on the Hyprland tests when they ran |
| `Build <host>` ×3 | `flake.lock`-changing PRs and merges (every-third-day lock update) + manual dispatch | Full system closures build |
| `Build gate` | Always (aggregate) | Required only when `flake.lock` changes; green on build success/skip |

**Lock consistency.** `flake.lock` must already match `flake.nix`: eval and
build run with `--no-update-lock-file`, so a mismatch fails instead of being
rewritten in the runner's checkout. Locally: `scripts/preflight.sh lock`.

Build triggers are decided by a paths-filter on `flake.lock` (not labels):
config-only PRs and config-only merges skip builds and get a green gate. A
lock-changing merge rebuilds on `main` so the new lock's store is cached in
`main`'s scope for later lock PRs; a config-only merge does not, because the
lock (and therefore the cache key) is unchanged.

Builds already evaluate the config, so the `eval` matrix is skipped whenever
builds run (lock-changing PRs/merges and manual dispatch). `Evaluate gate`
remains the required check in both cases: it requires the eval matrix when
builds are skipped, and the build result when they run. Config-only changes
therefore still block on a real evaluation, and branch protection only needs
the stable gate names, not the matrix jobs.

### Binary Cache (alexos.cachix.org)

- **Consumption**: build jobs install `alexos.cachix.org` as a substituter
  (cachix-action, pull-only) before building. `cachix use` replaces the
  installer's `extra-substituters`, so a following step re-adds the hosts'
  upstream caches (`hyprland`, `winapps`, `noctalia`) with `extra-` lines, and
  `cache.lantian.pub` (xddxdd's CachyOS kernel cache) only if a one-off probe
  reaches it: it has timed out from GitHub runners, and Nix's download retries
  would stall every command for minutes. The CachyOS kernel is not in
  `cache.nixos.org`, so when lantian is unreachable it must already be in
  `alexos.cachix.org`; otherwise it builds from source (~2 h per host). A
  dry-run step warns when that is about to happen. Seed the kernel by pushing
  its closure from a host (`cachix push alexos <kernel closure>`).
- **Kernel seeding (attended work)**: `cache.lantian.pub` times out from
  GitHub-hosted runners (TCP connect timeouts on 2026-12-23, while it answers
  from a workstation in about 0.5 s; cause unknown). So after a lock update
  that bumps `nix-cachyos-kernel`, the runners build the kernel from source
  (~2 h per host, free on a public repo) unless it is already in
  `alexos.cachix.org`. Unattended lock PRs can simply take that time. When you
  are waiting on a green `main`, seed it first from a host that reaches
  lantian, with the lock under test checked out and
  `CACHIX_AUTH_TOKEN=$(cat /run/secrets/cachix/auth-token)`:

  ```bash
  nix build --no-link --print-out-paths \
    '.#nixosConfigurations.nomad.config.boot.kernelPackages.kernel^*' |
    cachix push alexos
  nix build --no-link --print-out-paths \
    '.#nixosConfigurations.nomad.config.specialisation.eac-gaming.configuration.boot.kernelPackages.kernel^*' |
    cachix push alexos
  ```

  Pushing a built host closure (`...config.system.build.toplevel`) also seeds
  the module and initrd steps. Check an upload with
  `nix path-info --option narinfo-cache-negative-ttl 0 --store https://alexos.cachix.org <path>`
  (Nix remembers a failed lookup for an hour). Cachix can evict seeded paths;
  the dry-run step warns when the kernel derivation itself would be built.
- **Publishing**: every build step publishes to the cache regardless of the
  build outcome (`nix path-info --all | cachix push`). Cachix skips paths
  already present, so the full closure uploads with green and only the
  surviving constituents when red. Retries and local machines then pull
  the already-built parts instead of rebuilding.
- **Safety**: the cache does not gate anything. `Build gate` keeps failed
  lock-update builds out of `main`; content addressing keeps pulls correct. Pushing partial closures on a red build is therefore safe.

### Build Logging

Builds use `nix build --log-format raw-with-logs` and tee the human-readable
output to `build.log`. This is far smaller than the old `internal-json`
stream (~1 GB per job), so the Actions log stays readable while the job runs.
The failure-analysis step streams `build.log`, extracts failed derivation
paths from Nix's `error:` lines, and appends `nix log` tails to the PR
comment.

### Nix Store Caching (GitHub Actions cache)

`nix-community/cache-nix-action` snapshots the runner store in **build** jobs
only, keyed on `hashFiles('flake.lock')`. Restore uses host-specific
`restore-prefixes-all-matches` (`build-<host>-v3-<nix version>-`) so a fresh lock PR can
see caches from `main` and earlier runs, but never one saved by another Nix
(their store DB schemas differ and the merge fails). The previous `build-v1-` prefix never
matched the host-specific keys. Each build entry is capped at `3G` so three
host caches fit inside the repo-wide 10 GB limit; anything beyond the cap is
covered by cachix.

Eval jobs do not restore a store cache. Evaluation realizes nothing, so a
cache only saves re-fetching flake inputs; restoring the large eval entries
hung in `cache-nix-action`'s tar extraction and blocked the required gate
indefinitely (#162). The eval job instead fetches inputs directly and has a
15-minute `timeout-minutes` backstop, so a stall fails visibly instead of
holding every PR.

GHA store caches are best-effort (the 10 GB repo cap evicts old entries).
The cachix and upstream binary caches are the authoritative closure cache;
the GHA cache mainly avoids re-fetching flake inputs and recently built
stores.

A lock-changing merge runs the build on `main` so the new lock's entry lands
in `main`'s cache scope. Config-only merges skip that build: the key is
unchanged, so the entry already exists and the rebuild would save nothing.

### The private nixstead input

`nixstead` is a private repo. The build jobs publish their whole store, which would
include its source, so CI never fetches it: evals and builds replace it with
`.github/nixstead`, an empty package. A host therefore builds its own last few
derivations instead of taking them from the cache.

A fine-grained GitHub token (repository: `knoxode/nixstead` only, Contents: read) fetches
it everywhere else. Don't widen another token instead: whoever can write to nixstead's
`main` has root on the homelab. The same token goes in two places:

- the `NIXSTEAD_TOKEN` Actions secret, for the lock update;
- `nixstead/token` in `secrets/default.yaml`, which `modules/homelab/nixstead.nix` hands to
  Nix on every host.

A host's first rebuild with the input has to pass the token itself:

```sh
key=$(sudo cat /etc/ssh/ssh_host_ed25519_key | ssh-to-age -private-key)
token=$(SOPS_AGE_KEY=$key sops decrypt --extract '["nixstead"]["token"]' secrets/default.yaml)
NIX_CONFIG="extra-access-tokens = github.com/knoxode/nixstead=$token" nh os switch
```

### Required Status Checks

- `Evaluate gate` (aggregate) — passes on the host evals when builds are skipped, or on `Build` success when they run; required for all PRs and merges
- `Build gate` (aggregate) — only required when `flake.lock` changes; green when builds are skipped
- `Lint` — formatting, shellcheck, and deadnix; not required by default, add it to branch protection if desired

**Merges**: Squash-merges via auto-merge once required checks pass. Broken locks cannot reach `main` unverified.

- Config PRs merge in ~2 min (builds skip); a config-only merge is also
  eval-only. Auto-update builds on the host and fails before activation if
  the config cannot build.
- Lock PRs wait for full builds (minutes when upstream caches are warm;
  longer when a kernel or other input must build); the build also covers
  evaluation, so there is no separate eval wait

---

## Lock Update Automation

`Maintenance — Auto-update flake.lock` (`update-flake.yml`) opens a lock PR
every third day and arms auto-merge on it. Reuses the same PR branch — a red
lock PR is not duplicated on the next run; it rebases and retries. It updates
every input, not just nixpkgs.

GitHub can start scheduled workflows several hours after the cron time, so
"every third day" means one run per three-day window rather than exactly at
03:43 UTC. The Check schedule is later in the file and runs after the updater
in practice.

A lock update does not by itself invalidate the whole cache. The expensive
CachyOS kernel comes from a separate input; a kernel bump is
substituted from `cache.lantian.pub` when the runner can reach it, and
otherwise has to be seeded into `alexos.cachix.org` first.

---

## nixpkgs Channel Strategy
 
### Current: Follow nixos-unstable branch HEAD
 
```nix
nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable"
```
 
**Tradeoff:** Instant access to fixes/features vs. occasional broken rev.
 
**Mitigation:** Daily lock PR + build gate (3 hosts) blocks broken revs from `main`.
On red build, failure-analysis step posts PR comment with:
- Failed derivations + exit codes + log tails
- Upstream nixpkgs commit range (old-lock..new-lock) with GitHub compare link
- Ready-to-commit overlay snippet for affected host(s)
 
**Fix flow:** Maintainer commits overlay to lock PR branch → gate re-runs green → auto-merge.
When upstream fixes it, revert overlay → the next periodic update picks up the fixed rev.
 
**Pin tracking:** `pins.toml` lists every flake input held at a fixed rev
(reason, revert_when, since, track). `scripts/pins.sh check` (Lint) fails when
a rev-fixed input has no entry or an entry has no such input. `pin-tracker.yml`
runs when `pins.toml` changes on `main` and every Monday: it keeps one issue per
pin (age, upstream drift), comments weekly so the issue notifies again, reopens
it if closed early, and closes it when the entry is removed. `scripts/pins.sh
report [--ref origin/main]` prints the same summary locally; the weekly Discord digest
is a Hermes cron job that runs it (outside the repo). Keep the `pin:`/`unpin:` commit subjects as the changelog.
 
---

## Branch Protection

- Required checks: `Evaluate gate`; `Build gate` only for `flake.lock` updates
- Optional: `Lint` (formatting, shellcheck on every tracked bash script outside `modules/desktop/grim/config/`, deadnix)
- Auto-merge enabled via `gh pr merge --auto --squash` (GraphQL under the hood)
- Fine-grained PAT for CI: repo-scoped, Contents RW + Pull requests RW, no admin
- Token stored via sops-nix as `github/token` → materialized at `/run/secrets/github/token` (mode 0400)

---

## Pull Requests

Manage PRs with `gh` (authenticated as `knoxode` via
`~/.config/gh/hosts.yml`):

```sh
gh pr create --fill
gh pr merge --auto --squash <n>   # arm auto-merge
gh pr merge --squash <n>          # synchronous merge, only when green
```

No manual token or curl/GraphQL calls are needed for interactive work. Use
the fine-grained PAT only where a workflow/script cannot use `gh`:

```sh
GH_TOKEN=$(cat /run/secrets/github/token) gh <command>
```

Read the token per call; never export, print, or commit it.

**Skipped required checks** (config PRs where `Build *` jobs skip) count as satisfied. Cancelled or failed checks do not.

---

## Local Validation

`scripts/preflight.sh` is the single definition of the checks CI runs: lint
(Nix formatting, shellcheck, the Wi-Fi powersave test, deadnix) and an
evaluation of every host. CI's `Lint` and `Evaluate <host>` jobs call its
subcommands, so a local run cannot drift from CI. Run it once before shipping
a batch of changes, not for every small commit (about 3 minutes cold):

```bash
scripts/preflight.sh all            # lint + evaluate every host
scripts/preflight.sh eval nomad     # one host
scripts/preflight.sh lint           # lint only
scripts/preflight.sh lock           # flake.lock matches flake.nix
scripts/preflight.sh hyprland       # Hyprland module test suites
```

CI builds hosts only when `flake.lock` changes; for your own host use
`nixos-rebuild build --flake .#<host>` as the local equivalent. Other checks:

```bash
# Evaluate host config
nix eval '.#nixosConfigurations.reuby.config.<option>' --json

# Build host closure
nix build '.#nixosConfigurations.reuby.config.system.build.toplevel'

# Check flake
nix flake check
```