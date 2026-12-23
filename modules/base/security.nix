{
  flake.modules.nixos.common = {
    security.polkit.enable = true;
  };
}
