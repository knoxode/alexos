{
  flake.modules.nixos."nautilus" = {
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
