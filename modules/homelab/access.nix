# The owner's way in to the homelab: SSH hosts, secrets where `hl` looks for
# them, and two commands that read a token per call. Other accounts get none.
{
  flake.modules.nixos."homelab" = {
    config,
    host,
    lib,
    pkgs,
    ...
  }: let
    inherit (config.alexos) owner;

    root = address: ''
      HostName ${address}
        User root
        IdentityFile ~/.ssh/id_homelab
        IdentitiesOnly yes
    '';
    sshConfig = pkgs.writeText "ssh-config" ''
      Host ag
        ${root "192.168.1.118"}
      Host plex
        ${root "192.168.1.21"}
      Host prox
        ${root "192.168.1.43"}
      Host arc-login.arc.ox.ac.uk
        User reub0524
    '';
  in {
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({config, ...}: {
        config = lib.mkIf config.owner {
          files = {
            ".ssh/config" = sshConfig;
            ".ssh/id_homelab" = "/run/secrets/homelab/ssh/${host}/id_ed25519";
            ".config/homelab/env" = "/run/secrets/homelab/env/${host}";
          };

          # Read secrets per call instead of exporting them into every shell.
          packages = [
            (pkgs.writeShellScriptBin "cf-token" ''
              [ $# -gt 0 ] || { echo "usage: cf-token <command> [args...]" >&2; exit 2; }
              exec env CLOUDFLARE_API_TOKEN="$(cat /run/secrets/homelab/cloudflare/api_token)" "$@"
            '')
            (pkgs.writeShellScriptBin "gh-token" ''
              [ $# -gt 0 ] || { echo "usage: gh-token <command> [args...]" >&2; exit 2; }
              exec env GH_TOKEN="$(cat /run/secrets/homelab/github/${host}/token)" ${pkgs.gh}/bin/gh "$@"
            '')
          ];
        };
      }));
    };

    config.environment = {
      # `hl` is symlinked to ~/.local/bin by the setup docs; keep it on PATH.
      localBinInPath = true;

      interactiveShellInit = ''
        if [ "''${USER-}" = ${owner} ]; then
          alias ag='ssh ag' plex='ssh plex' prox='ssh prox'
        fi
      '';
    };
  };
}
