{
  flake.modules.nixos.common = {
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

    # zsh completion: the registered modules, then hand over to the module's own
    # `_aos_<module>` function (shipped with its package) for what follows.
    moduleLine = name: command: "${lib.escapeShellArg "${name}:${command.description}"}";

    completion = pkgs.writeTextDir "share/zsh/site-functions/_aos" ''
      #compdef aos

      local -a modules
      modules=(
        ${lib.concatStringsSep "
      " (lib.mapAttrsToList moduleLine cfg.commands)}
      )

      if (( CURRENT == 2 )); then
        _describe -t modules 'aos module' modules
        return
      fi

      local fn="_aos_''${words[2]//-/_}"
      if (( ''${+functions[$fn]} )) || autoload -Uz +X "$fn" 2>/dev/null; then
        words=("aos-$words[2]" "''${(@)words[3,-1]}")
        (( CURRENT -= 1 ))
        "$fn"
      fi
    '';

    # Each module's own completion function (`_aos_<module>`, shipped with its
    # package) linked into the aos package. The module packages themselves are
    # only reached by absolute path, so without this their completions are on no
    # fpath, and Tab stops working after `aos <module>`.
    moduleCompletions = pkgs.runCommand "aos-module-completions" {} ''
      mkdir -p $out/share/zsh/site-functions
      ${lib.concatMapStrings (command: ''
        if [ -d ${command.package}/share/zsh/site-functions ]; then
          ln -s ${command.package}/share/zsh/site-functions/* $out/share/zsh/site-functions/
        fi
      '') (lib.attrValues cfg.commands)}
    '';

    script = pkgs.writeShellApplication {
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

    aos = pkgs.symlinkJoin {
      name = "aos";
      paths = [script completion moduleCompletions];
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
  };
}
