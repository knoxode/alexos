# Secrets Management

**Source**: `.sops.yaml` + `modules/secrets/sops.nix`

---

## Overview

Secrets are managed with **sops-nix** and materialized at `/run/secrets/<name>`. Each file is
encrypted to the hosts that need it, by their SSH host keys, and to one recovery key.

---

## Structure

```
.sops.yaml                # Who can open which file
secrets/
├── default.yaml          # Shared by every host
├── cachix.yaml, hermes.yaml
└── hosts/<host>.yaml     # One host's own
```

---

## Adding a Secret

sops doesn't look at the SSH host key by itself, so hand it over:

```bash
SOPS_AGE_KEY="$(sudo cat /etc/ssh/ssh_host_ed25519_key | ssh-to-age -private-key)" sops secrets/default.yaml
```

That opens the file in `$EDITOR`. A host can open its own file and the shared ones; the
recovery key opens them all.

---

## Accessing in Nix

```nix
{ config, ... }: {
  environment.variables.GITHUB_TOKEN = config.sops.secrets.github_token;
}
```

Or as file:
```nix
{ config, ... }: {
  systemd.services.my-service.environment.GITHUB_TOKEN_FILE = config.sops.secrets.github_token;
}
```

---

## Materialization

Secrets are materialized at `/run/secrets/<name>` (mode 0400).

**Never**:
- Export secrets to environment variables globally
- Print secrets in logs/output
- Commit plaintext secrets

**Always**:
- Read per-call: `TOKEN=$(cat /run/secrets/github/token)`
- Use `sops.secrets.<name>` in Nix config
- Rotate via editing it with sops + rebuild if compromised (401 from GitHub API)

---

## GitHub Token (Example)

Used for auto-merge PR workflow:

```bash
# Read per-call
TOKEN=$(cat /run/secrets/github/token)
curl -H "Authorization: Bearer $TOKEN" ...
```

**Token scope**: Fine-grained PAT (repo: Contents RW + Pull requests RW, no admin). Expires — rotate via editing it with sops + rebuild.

---

## Rotation

1. Generate new secret (GitHub PAT, API key, etc.)
2. Update the value, as in [Adding a Secret](#adding-a-secret)
3. Commit + push
4. Rebuild affected hosts: `nixos-rebuild switch` / `home-manager switch`
5. Verify new secret works
6. Revoke old secret