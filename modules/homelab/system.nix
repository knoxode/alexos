# Homelab access bootstrap.
#
# sops-nix holds only what the host needs to reach the control planes:
#   - a per-host SSH key, authorised on ag/plex/prox;
#   - a per-host Infisical machine identity + Portainer token for `hl`;
#   - a Cloudflare API token, read per call.
#
# Everything else should be pulled from Infisical at use time rather than
# copied into this file. See homelab-ag docs/unified-access.md.
{
  flake.modules.nixos."homelab" = {
    config,
    host,
    flakeRoot,
    inputs,
    ...
  }: let
    hostFile = flakeRoot + "/secrets/hosts/${host}.yaml";
  in {
    home-manager.sharedModules = [inputs.self.modules.homeManager.homelab];

    sops.secrets = {
      "homelab/ssh/${host}/id_ed25519" = {
        sopsFile = hostFile;
        key = "homelab/ssh/id_ed25519";
        owner = config.alexos.owner;
        mode = "0400";
      };
      "homelab/env/${host}" = {
        sopsFile = hostFile;
        key = "homelab/env";
        owner = config.alexos.owner;
        mode = "0400";
      };
      "homelab/cloudflare/api_token" = {
        owner = config.alexos.owner;
        mode = "0400";
      };
      "homelab/github/${host}/token" = {
        sopsFile = hostFile;
        key = "homelab/github/token";
        owner = config.alexos.owner;
        mode = "0400";
      };
    };

    # Pinned host keys (ssh-keyscan ed25519, 2026-12-07). System-wide so any user
    # gets the same trust anchors without an interactive prompt.
    programs.ssh.knownHosts = {
      ag = {
        hostNames = ["ag" "192.168.1.118"];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFu+e8GNYepuXBDoRU2aJKlB80R3TN9gIR7E5kpPMYmX";
      };
      plex = {
        hostNames = ["plex" "192.168.1.21"];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICYRQcXkN8+txTgECjR+Ub+Jvq8sfPVaIEUbAOdpy5fB";
      };
      prox = {
        hostNames = ["prox" "192.168.1.43"];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAb0a3R81qykU+llbOV+dknhvW9yHGJQexG9SyZ+ptEh";
      };
    };
  };
}
