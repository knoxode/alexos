{
  flake.modules.nixos."nh" = {
    config,
    pkgs,
    repoRoot,
    ...
  }: {
    programs.nh = {
      enable = true;
      clean = {
        enable = true;
        extraArgs = "--keep ${toString config.alexos.host.keepGenerations}";
      };
      flake = repoRoot;
    };

    environment.systemPackages = with pkgs; [
      nix-output-monitor
      nvd
    ];
  };
}
