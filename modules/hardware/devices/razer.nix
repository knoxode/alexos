{
  flake.modules.nixos."razer" = {
    config,
    pkgs,
    ...
  }: {
    hardware.openrazer = {
      enable = true;
      users = [config.alexos.owner];
    };
    environment.systemPackages = [pkgs.polychromatic];
  };
}
