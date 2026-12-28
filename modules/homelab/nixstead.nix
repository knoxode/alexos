# The `nixstead` command for the homelab, with its zsh completion, and `nsd`, which is
# the same command as the files in the checkout have it now.
{inputs, ...}: {
  flake.modules.nixos.common = {
    config,
    lib,
    pkgs,
    ...
  }: {
    environment.systemPackages = [
      inputs.nixstead.packages.${pkgs.stdenv.hostPlatform.system}.nixstead

      # Not an alias: Tab would complete `nix run`.
      (pkgs.writeShellApplication {
        name = "nsd";
        text = ''exec ${lib.getExe config.nix.package} run "$HOME/nixstead#nixstead" -- "$@"'';
      })
      (pkgs.writeTextDir "share/zsh/site-functions/_nsd" ''
        #compdef nsd
        _nixstead "$@"
      '')
    ];

    # The repo is private, and the nightly auto-update has no SSH agent to fetch it with.
    sops = {
      secrets."nixstead/token" = {};
      templates.nix-access-tokens = {
        content = "extra-access-tokens = github.com/knoxode/nixstead=${config.sops.placeholder."nixstead/token"}";
        inherit (config.alexos) owner;
      };
    };
    nix.extraOptions = "!include ${config.sops.templates.nix-access-tokens.path}";
  };
}
