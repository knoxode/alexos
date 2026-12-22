{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.alexos.aos;

  # `aos <name> ...` runs `aos-<name> ...` from the registered package.
  dispatch = name: command: ''
    ${name})
      shift
      exec ${command.package}/bin/aos-${name} "$@"
      ;;
  '';

  helpLine = name: command: "printf '  %-12s %s\\n' ${lib.escapeShellArg name} ${lib.escapeShellArg command.description}";

  aos = pkgs.writeShellApplication {
    name = "aos";
    text = ''
      usage() {
        echo "aos: alexos tools, by module"
        echo
        echo "usage: aos <module> <command> [args]"
        echo
        ${
        if cfg.commands == {}
        then ''echo "  (no modules registered)"''
        else lib.concatStringsSep "\n        " (lib.mapAttrsToList helpLine cfg.commands)
      }
        echo
        echo "Run 'aos <module>' for that module's commands."
      }

      case "''${1:-}" in
        "" | -h | --help | help)
          usage
          ;;
        ${lib.concatStrings (lib.mapAttrsToList dispatch cfg.commands)}
        *)
          echo "aos: unknown module '$1'" >&2
          usage >&2
          exit 2
          ;;
      esac
    '';
  };
in {
  options.alexos.aos = {
    commands = lib.mkOption {
      description = ''
        Modules that plug into the `aos` command. A module registers a package
        that provides `bin/aos-<name>`; `aos <name> ...` then runs it, and
        `aos --help` lists it.
      '';
      default = {};
      example = lib.literalExpression ''
        {
          hypr = {
            package = pkgs.aos-hypr;
            description = "Hyprland config tools";
          };
        }
      '';
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          package = lib.mkOption {
            type = lib.types.package;
            description = "Package providing bin/aos-<name>.";
          };
          description = lib.mkOption {
            type = lib.types.str;
            description = "One line for `aos --help`.";
          };
        };
      });
    };

    package = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      description = "The built `aos` command.";
    };
  };

  config = {
    assertions = [
      {
        assertion = lib.all (name: builtins.match "[a-z][a-z0-9-]*" name != null) (lib.attrNames cfg.commands);
        message = "alexos.aos.commands: names must be lowercase letters, digits and dashes, starting with a letter.";
      }
    ];

    alexos.aos.package = aos;
    environment.systemPackages = [aos];
  };
}
