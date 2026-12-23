{
  flake.modules.nixos."timezoned" = {
    services.automatic-timezoned.enable = true;
  };
}
