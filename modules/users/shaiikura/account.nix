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
      profilePicture = "jpg";
      wallpaper = "wallhaven-2y7q2y.png";
      assets = {
        wallpapers = "1crgh0rmraj0jysshxw51v39982yh9qw2ynylvjvhnk65yg235bm";
        profile = "0kxjiyn0yh6fsijc0m6mscwy1vivi8pv7pixsbjx2idwwss6l30z";
      };
      obsidian.enable = true;
    };
  };
}
