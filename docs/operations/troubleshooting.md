# Troubleshooting
 
**Source**: `README.md` — "When something breaks" section
 
---
 
## Red Lock PR (Build Failure)
 
A red lock PR means one of the moved inputs broke the closure build.
 
`nixpkgs` follows HEAD, so the new nixpkgs rev is a candidate. Suspect any
input that moved in the diff; the failure comment names the failed
derivations and the nixpkgs commit range.
 
### Diagnose: Which Package Failed?
 
The failed build PR has a comment from the failure-analysis step listing:
- Every failed derivation with exit code
- Last 30 log lines per failure
- Upstream nixpkgs commit range (old-lock..new-lock) with compare link
 
### Bisect: What Changed Between Locks?
 
```bash
# 1. Compare derivations (root cause of changes)
OLD_DRV=$(nix path-info --derivation --reference-lock-file flake.lock.old \
  ".#nixosConfigurations.reuby.config.system.build.toplevel")
NEW_DRV=$(nix path-info --derivation \
  ".#nixosConfigurations.reuby.config.system.build.toplevel")
nix run github:NixOS/nixpkgs#nix-diff -- $OLD_DRV $NEW_DRV
 
# 2. Compare built closures (package versions)
nix build --no-link --out-link old-result ".#..." --reference-lock-file flake.lock.old
nix build --no-link --out-link new-result ".#..."
nix store diff-closures ./old-result ./new-result
 
# 3. Upstream commit range (resolve the root input: a node literally
#    named "nixpkgs" may be a transitive input such as the kernel's)
OLD_REV=$(jq -r '(.nodes.root.inputs.nixpkgs) as $n | .nodes[$n].locked.rev' flake.lock.old)
NEW_REV=$(jq -r '(.nodes.root.inputs.nixpkgs) as $n | .nodes[$n].locked.rev' flake.lock)
# https://github.com/NixOS/nixpkgs/compare/OLD_REV...NEW_REV
```
 
### Unblock: Pin Broken Input
 
Pin the offending input to its last-known-good rev in `flake.nix`:
 
```nix
firefox.url = "github:nix-community/flake-firefox-nightly/7a44b6c";  # temporarily
```
 
**For nixpkgs HEAD failures:** Add a temporary overlay in
`modules/core/system.nix` (vendor the package under `modules/packages/` if
needed):

```nix
nixpkgs.overlays = [(final: prev: {broken-pkg = prev.broken-pkg_lastGood;})];
```
 
Commit with message: `pin: <pkg> — Revert when nixpkgs#<PR> lands`. The pin tracker opens an issue for it when the commit lands on `main`. Remove the pin with an `unpin: <pkg> — ...` commit so the tracker closes the issue automatically.
 
This is the same pattern as the long-standing `nixpkgs-snapgene` pin.
 
---

## One-Machine Emergency (Fix Not in the Daily Lock Yet)

Rebuild locally with a fresh nixpkgs input — touch nothing in the repo:

```sh
nixos-rebuild switch --flake .#reuby \
  --override-input nixpkgs github:NixOS/nixpkgs/nixos-unstable
```

---

## Refresh the Lock Now

Don't wait for the daily job: update the input, commit `flake.lock`, open a
PR, and let the build gate verify the exact rev.

```sh
nix flake update nixpkgs   # or omit the input to update everything
```

---

## Cache / Channel Monitoring

| URL | Purpose |
|-----|---------|
| <https://channels.nixos.org/nixos-unstable> | Published revision + "last updated" |
| <https://channels.nixos.org/nixos-unstable/git-revision> | Same as plain text (for scripts) |
| <https://hydra.nixos.org/jobset/nixpkgs/unstable> | Jobset feeding the channel. "Last checked: with errors" = latest HEAD still failing |
| <https://nixpk.gs/pr-tracker.html?branch=nixos-unstable> | Track nixpkgs PR through merge → channel → release |

HEAD can be ahead of the channel, so a missing cache entry is expected
sometimes; that is what the 3-host build gate is for.

**Lock PR diff is self-reporting**: If it contains no `nixpkgs` lines, the
nixpkgs input did not move that day.

---

## Common Issues

| Symptom | Likely Cause | Fix |
|---------|--------------|-----|
| Lock PR fails to build | Any moved input (including nixpkgs HEAD) | Pin the input to a last-good rev |
| Config evaluates but doesn't build | Runtime dependency missing | Check `buildInputs` / `nativeBuildInputs` |
| Hyprland reload breaks | Lua error in event handler | Check `~/.local/state/hypr/alexos.log` |
| Home Manager switch fails | Option value changed type | Check option docs at <https://search.nixos.org/options> |
| eduroam asks for a password on reconnect | A saved profile won autoconnect, or the profile was autoconnect-blocked | See [eduroam reconnects](#eduroam-reconnects) |

### eduroam reconnects

The managed `eduroam` profile (`modules/core/networkProfiles/eduroam.nix`)
holds a system-owned password, filled from sops into the root-only runtime
keyfile at boot, so no secret agent or desktop login is involved. It should
rejoin unattended, before anyone logs in, and keeps retrying
(`autoconnect-retries = 0`).

The anonymous outer identity's year tag must match the RADIUS CA year
(`__ox-2025__…` with the 2025 CA); a mismatch fails in about a second with
EAP-FAILURE, which looks like a bad password but is not.

```bash
nmcli -f NAME,AUTOCONNECT,AUTOCONNECT-PRIORITY,FILENAME con show
nmcli -f GENERAL.STATE,connection.autoconnect-retries,802-1x.password-flags con show eduroam   # flags 0
```

A profile saved by hand on the same SSID (priority 0) can compete with the
managed one (priority 100). Once it is confirmed obsolete, turn off its
autoconnect rather than deleting it, so it can be restored:

```bash
nmcli con mod "<old profile>" connection.autoconnect no
```

To test without a desktop agent, from a local console (never remotely over
the Wi-Fi being tested): log out of the desktop, then
`sudo systemctl restart NetworkManager` and check that `eduroam` reaches
`activated` and `wg0` recovers (`ping 10.8.0.1`).

---

## Quick Commands

```bash
# Evaluate single host
nix eval '.#nixosConfigurations.reuby.config.<option>'

# Build without switching
nix build '.#nixosConfigurations.reuby.config.system.build.toplevel'

# Check flake inputs
nix flake metadata

# Show lock diff
nix flake lock --dry-run
```