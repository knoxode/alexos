{
  flake.modules.nixos.common = _: {
    security.polkit.enable = true;
  };
}
