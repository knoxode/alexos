{
  inputs,
  lib,
  ...
}: {
  # Not the wrapper of nix-wrapper-modules: its settings have no completion.
  flake.wrappers.noctalia = {
    config,
    pkgs,
    wlib,
    ...
  }: {
    imports = [wlib.modules.default];
    options.settings = import ./_settings-type.nix {
      inherit lib;
      pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
    };
    config = {
      package = pkgs.noctalia;
      env.NOCTALIA_CONFIG_HOME = placeholder "out";
      constructFiles.settings = {
        relPath = "noctalia/config.toml";
        content = builtins.toJSON config.settings;
        # Noctalia names what it does not understand, and an error fails the build.
        builder = ''
          ${pkgs.remarshal}/bin/json2toml "$1" "$2"
          ${lib.getExe pkgs.noctalia} config validate "$2"
        '';
      };
    };
  };

  flake.modules.nixos.desktop = {
    config,
    pkgs,
    ...
  }: let
    suspend = config.alexos.host.suspendOnIdle;
  in {
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({
        config,
        name,
        ...
      }: let
        wallpapers = "/home/${name}/Pictures/DesktopBackground";
      in {
        options.wallpaper = lib.mkOption {
          type = lib.types.str;
          default = "";
          description = "Wallpaper filename under ~/Pictures/DesktopBackground.";
        };

        config = {
          wrappers.noctalia = {
            enable = lib.mkDefault true;
            settings = {
              idle.behavior.suspend.enabled = suspend;
              shell.avatar_path = "/home/${name}/.face";
              wallpaper.directory = wallpapers;
            };
          };
          files.".cache/noctalia/wallpapers.json" = pkgs.writeText "wallpapers.json" (builtins.toJSON {
            defaultWallpaper = "${wallpapers}/${config.wallpaper}";
          });
        };
      }));
    };

    # The system-wide package is the plain one; an account's own comes first.
    config.programs.noctalia.enable = true;
  };
}
