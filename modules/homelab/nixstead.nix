# The `nixstead` command for the homelab, with its zsh completion.
{inputs, ...}: {
  flake.modules.nixos.nixstead = {
    config,
    pkgs,
    ...
  }: {
    environment.systemPackages = [
      inputs.nixstead.packages.${pkgs.stdenv.hostPlatform.system}.nixstead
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
