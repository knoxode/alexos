{
  flake.modules.nixos."desktop-assets" = {
    lib,
    pkgs,
    ...
  }: {
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({
        config,
        name,
        ...
      }: let
        mainUrl = "https://pub-5091b3de9360409687d69cad055e35dc.r2.dev";
        wallpapers = pkgs.fetchurl {
          url = "${mainUrl}/${name}/DesktopBackground.tar.gz";
          sha256 = config.assets.wallpapers;
        };
      in {
        config.files = {
          "Pictures/DesktopBackground" = pkgs.runCommand "extractWallpapers" {} ''
            mkdir -p $out
            tar -xzf ${wallpapers} -C $out
          '';
          ".face" = pkgs.fetchurl {
            url = "${mainUrl}/${name}/profile.${config.profilePicture}";
            sha256 = config.assets.profile;
          };
        };
      }));
    };
  };
}
