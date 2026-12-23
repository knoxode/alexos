---
name: nix-validation
description: Validate NixOS changes with the cheapest meaningful check. Use when editing modules, host profiles, packages, or flake outputs.
---

# Nix validation

How the Nix itself is written: `docs/nix-style.md`.

Use the narrowest check that can fail for this change. Do not skip validation
because an earlier check passed.

## Order

1. **Option or value:** evaluate the affected option.

   ```sh
   nix eval '.#nixosConfigurations.<host>.config.<option>'
   nix eval '.#nixosConfigurations.<host>.config.alexos.users.<user>.<option>'
   ```

   Add `--json` when the agent needs to compare structured values.

2. **Module change:** evaluate the affected host config. For a shared module,
   evaluate every host it reaches (`reuby`, `node`, `nomad`).
3. **System integration:** run `nix build` only when evaluation cannot catch
   the problem. A successful eval is not a successful build.
4. **Formatting:** run the flake formatter, not a hand-formatted diff.

## Hard rules

- Never run `nixos-rebuild switch`, `test`, or `boot` unless the request
  explicitly says to activate the host.
- Never edit `flake.lock`, run `nix flake update`, or add/remove inputs.
- Do not run interactive apps or dependency updates.
- Put a timeout on anything that could block, and investigate before retrying.
- Report the exact command and result. Do not claim a host works because eval
  passed.

## nix-agent tools

When the `nix-agent` MCP is connected, prefer it for operational checks:

- `build` starts a background build without activation.
- `diff` shows package adds/removes/version changes for a switch.
- `eval` and `locate` answer option and file-location questions.
- `check` runs `dry-build` / `dry-activate`.

`switch` and `generations` require a human. Leave privileged automation off.
