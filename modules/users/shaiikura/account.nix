let
  keys = import ../_keys.nix;
in {
  flake.modules.nixos."user-shaiikura" = {
    alexos.users.shaiikura = {
      owner = true;
      description = "Alex Ryder";
      hashedPassword = "$6$14MwOQmWC/c0B5Uf$asW2FXs8oG8imtSPs9nLaXnZk1VKduLYz5l6TGBqLS8H64sWmONDOhUlTpHZ8HEl/UsKjD1SoGPyUECAju55z0";
      authorizedKeys = keys.shared ++ keys.opencodeServer;
      linger = true;
    };
  };
}
