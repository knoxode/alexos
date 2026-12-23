# Homelab access

`modules/homelab/system.nix` and `modules/homelab/access.nix` give every alexos host
the same declared path to the homelab:

- per-host SSH key, authorised on `prox`, `ag` and `plex`;
- pinned SSH host keys for those three hosts;
- per-host `~/.config/homelab/env` for `hl` (Infisical + Portainer);
- a Cloudflare API token for per-call use;
- `cf-token` and `gh-token` wrappers that read secrets per call.

All of it comes from `secrets/secrets.yaml` through sops-nix. Nothing is copied
into the Nix store; the links in the home directory point at `/run/secrets/...`.

## Secrets layout

```
homelab:
  ssh:
    reuby:
      id_ed25519
    node:
      id_ed25519
    nomad:
      id_ed25519
  env:
    reuby: |
      INFISICAL_CLIENT_ID=...
      INFISICAL_CLIENT_SECRET=...
      PORTAINER_URL=https://192.168.1.118:9443
      PORTAINER_TOKEN=...
    node: ...
    nomad: ...
  cloudflare:
    api_token: ...
  github:
    reuby:
      token: ...
    node: ...
    nomad: ...
```

The SSH keys are per host on purpose: retiring one host means deleting one key
from `authorized_keys`, not rotating a fleet-wide secret.

`homelab/env/reuby` and `homelab/env/node` use their own Infisical machine
identities. `homelab/env/nomad` still contains the copied reuby identity; replace
it with nomad's own client secret when the host is powered on.

`homelab/github/<host>/token` is separate from the `github/token` PAT that the
nixos-config PR automation uses. Fill each host's with a token that can read the
three repositories (`nixos-config`, `homelab-ag`, `insertscout`); replace it with
the GitHub App installation token when that lands.
`homelab/cloudflare/api_token` is a shared, scoped Cloudflare token, not a
global API key.

The project is at its four-identity limit: `reuby`, `node`, `nomad` and
`backup`. The former `ci-deploy` identity was merged into `backup`; adding a host
means retiring or consolidating one.

## One-time install on the homelab hosts

Each alexos public key must be added to `root`'s `authorized_keys` on `prox`,
`ag` and `plex` once. Run this from a machine that already has working access
(or the Proxmox console for `prox`):

```sh
for h in reuby node nomad; do
  ssh-keygen -y -f "/run/secrets/homelab/ssh/$h/id_ed25519"
done
```

Append the three lines to `/root/.ssh/authorized_keys` on each host. The loop is
idempotent per line:

```sh
install -d -m700 /root/.ssh
touch /root/.ssh/authorized_keys
while IFS= read -r key; do
  grep -qxF "$key" /root/.ssh/authorized_keys || echo "$key" >> /root/.ssh/authorized_keys
done <<'EOF'
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICDsB/qGxHyZ6sbN5fa5mko7/wSHxxvbDw2ZGsG1BMcf alexos-homelab-reuby
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBYP8GMAeLgD5eWRfMoqaUFp5XexyRUEahIf383qbOJU alexos-homelab-node
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOz65p0qII2eLWmpor3jgcJ2Bdj0WSPlaRzSBqr892ej alexos-homelab-nomad
EOF
chmod 600 /root/.ssh/authorized_keys
```

These are unrestricted keys: they grant a root shell. That is the phase-0
trade-off; the SSH CA in the unified-access plan is the way to make them
short-lived and principal-bound.

## Verify

After `nh os switch`:

```sh
ssh ag hostname
ssh plex hostname
ssh prox hostname
hl whoami
cf-token curl -s https://api.cloudflare.com/client/v4/user/tokens/verify
gh-token auth status
```

## Rotation and retirement

- **Host retired:** delete `homelab/ssh/<host>/id_ed25519` and `homelab/env/<host>`
  from sops, remove that host's line from the three `authorized_keys`, and rebuild
  the host (or wipe it).
- **Key rotated:** generate a new key, `sops set` it for that host, rebuild, then
  replace the old line on the three hosts.
- **Env rotated:** update the host's `env` block with `sops`, rebuild. The `hl`
  token cache in `~/.cache/homelab/` expires; delete it if needed.

## Not handled here yet

- `hl` itself is not installed by this module. On a host with the homelab
  checkout, link it:
  `mkdir -p ~/.local/bin && ln -sf ~/coding_projects/homelab-ag/scripts/hl ~/.local/bin/hl`.
  `~/.local/bin` is already on the managed `PATH`.
- Infisical identities for `reuby` and `node` are in place; `nomad` is pending
  until the host is powered on. The GitHub App, per-purpose Cloudflare tokens,
  SSH CA and per-host age keys are still open. The target model is in the
  homelab-ag repository, `docs/unified-access.md`.
- The sops age key is currently shared at `~/.config/sops/age/keys.txt`. Moving
  to per-host age keys (or SSH host keys) is part of the unified-access work.
