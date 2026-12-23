{
  flake.modules.nixos."nautilus-related" = {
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
