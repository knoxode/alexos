{
  flake.modules.nixos.common = {
    config,
    lib,
    pkgs,
    ...
  }: {
    options.alexos.host = {
      keepGenerations = lib.mkOption {
        type = lib.types.ints.positive;
        default = 3;
        description = ''
          System generations kept by garbage collection (nh clean --keep), and
          nothing else: no age rule. The boot menu lists at most this many,
          capped at 5 to bound ESP use, so every listed entry survives the next
          clean.
        '';
      };
    };

    config = {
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
  };
}
