{
  flake.modules.nixos.gaming = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [
      mangohud
      # Default bundles jdk25+21+17+8 (~1.6 GiB). Minecraft 26.x needs Java 25.
      (prismlauncher.override {jdks = [jdk25];})
      mesa
    ];
  };
}
