{
  flake.modules.homeManager."noctalia" = {
    config,
    osConfig,
    pkgs,
    ...
  }: let
    wallpapersJson = builtins.toJSON {
      defaultWallpaper = "${config.home.homeDirectory}/Pictures/DesktopBackground/${osConfig.alexos.users.${config.home.username}.wallpaper}";
    };
  in {
    home.file.".cache/noctalia/wallpapers.json".source =
      pkgs.writeText "wallpapers.json" wallpapersJson;
  };
}
