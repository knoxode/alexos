{
  flake.modules.nixos."gaming-packages" = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [
      mangohud
      # Default bundles jdk25+21+17+8 (~1.6 GiB); Minecraft downloads its
      # own JRE at runtime, so keep only one for the system Java setting.
      (prismlauncher.override {jdks = [jdk21];})
      gamemode
      mesa
    ];
  };
}
