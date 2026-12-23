{
  flake.modules.homeManager."homelab" = {
    config,
    host,
    lib,
    osConfig,
    pkgs,
    ...
  }:
    lib.mkIf (config.home.username == osConfig.alexos.owner) {
      programs.ssh = {
        enable = true;
        enableDefaultConfig = false;
        settings = {
          # Equivalent of the old built-in default config, now explicit.
          "*" = {
            ForwardAgent = false;
            AddKeysToAgent = "no";
            Compression = false;
            ServerAliveInterval = 0;
            ServerAliveCountMax = 3;
            HashKnownHosts = false;
            UserKnownHostsFile = "~/.ssh/known_hosts";
            ControlMaster = "no";
            ControlPath = "~/.ssh/master-%r@%n:%p";
            ControlPersist = "no";
          };
          ag = {
            HostName = "192.168.1.118";
            User = "root";
            IdentityFile = "${config.home.homeDirectory}/.ssh/id_homelab";
            IdentitiesOnly = true;
          };
          plex = {
            HostName = "192.168.1.21";
            User = "root";
            IdentityFile = "${config.home.homeDirectory}/.ssh/id_homelab";
            IdentitiesOnly = true;
          };
          prox = {
            HostName = "192.168.1.43";
            User = "root";
            IdentityFile = "${config.home.homeDirectory}/.ssh/id_homelab";
            IdentitiesOnly = true;
          };
          # Preserve the manually managed entry that home-manager now owns.
          "arc-login.arc.ox.ac.uk" = {
            HostName = "arc-login.arc.ox.ac.uk";
            User = "reub0524";
          };
        };
      };

      home.file = {
        ".ssh/id_homelab".source = config.lib.file.mkOutOfStoreSymlink "/run/secrets/homelab/ssh/${host}/id_ed25519";
        ".config/homelab/env".source = config.lib.file.mkOutOfStoreSymlink "/run/secrets/homelab/env/${host}";
      };

      # `hl` is symlinked here by the setup docs; keep it on PATH.
      home.sessionPath = ["${config.home.homeDirectory}/.local/bin"];

      # Read secrets per call instead of exporting them into every shell.
      home.packages = [
        (pkgs.writeShellScriptBin "cf-token" ''
          [ $# -gt 0 ] || { echo "usage: cf-token <command> [args...]" >&2; exit 2; }
          exec env CLOUDFLARE_API_TOKEN="$(cat /run/secrets/homelab/cloudflare/api_token)" "$@"
        '')
        (pkgs.writeShellScriptBin "gh-token" ''
          [ $# -gt 0 ] || { echo "usage: gh-token <command> [args...]" >&2; exit 2; }
          exec env GH_TOKEN="$(cat /run/secrets/homelab/github/${host}/token)" ${pkgs.gh}/bin/gh "$@"
        '')
      ];

      home.shellAliases = {
        ag = "ssh ag";
        plex = "ssh plex";
        prox = "ssh prox";
      };
    };
}
