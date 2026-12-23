{
  flake.modules.nixos."nh" = {
    config,
    pkgs,
    ...
  }: {
    programs.nh = {
      enable = true;
      clean = {
        enable = true;
        extraArgs = "--keep ${toString config.alexos.host.keepGenerations}";
      };
      flake = config.alexos.repoRoot;
    };

    environment.systemPackages = with pkgs; [
      nix-output-monitor
      nvd
    ];
  };
}
