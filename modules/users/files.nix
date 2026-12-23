# Files and packages for one account: what a NixOS module sets when an account
# should get something the others do not, or when a program only reads its
# config from the home directory. Anything that can be the same for everyone
# belongs in environment.* or programs.* instead.
{
  flake.modules.nixos."users" = {
    config,
    lib,
    pkgs,
    ...
  }: let
    linkFiles = pkgs.writeShellApplication {
      name = "alexos-link-files";
      runtimeInputs = with pkgs; [coreutils findutils gnugrep systemd];
      text = builtins.readFile ./link-files.sh;
    };

    manifest = name: user:
      pkgs.writeText "home-files-${name}" (lib.concatStrings (
        lib.mapAttrsToList (path: target: "${path}\t${target}\n") user.files
      ));
  in {
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          packages = lib.mkOption {
            type = lib.types.listOf lib.types.package;
            default = [];
            description = "Packages only this account gets.";
          };
          files = lib.mkOption {
            # Interpolated, so a path in the repo becomes its copy in the store.
            type = lib.types.attrsOf (lib.types.coercedTo (lib.types.either lib.types.package lib.types.path) (p: "${p}") lib.types.str);
            default = {};
            example = lib.literalExpression ''{".config/foo/config" = ./config;}'';
            description = ''
              Links in this account's home: the path below it, and what the link
              points at (a file or directory). Made at every switch and login. A
              real file already at the path is left alone, with a warning.
            '';
          };
        };
      });
    };

    config = {
      users.users = lib.mapAttrs (_: user: {inherit (user) packages;}) config.alexos.users;

      system.userActivationScripts.homeFiles = ''
        case "$(${pkgs.coreutils}/bin/id -un)" in
        ${lib.concatStrings (lib.mapAttrsToList (name: user: ''
            ${name}) ${lib.getExe linkFiles} ${manifest name user} ;;
          '')
          config.alexos.users)}
        esac
      '';
    };
  };
}
