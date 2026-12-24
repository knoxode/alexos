{
  flake.modules.nixos.desktop = {
    pkgs,
    lib,
    ...
  }: {
    services.gvfs = {
      enable = true;
      package = lib.mkForce pkgs.gnome.gvfs;
    };
  };
}
