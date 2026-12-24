{
  flake.modules.nixos.desktop = {
    config,
    lib,
    ...
  }: {
    options.alexos.hyprland = lib.mkOption {
      type = lib.types.submodule {
        options = {
          latitude = lib.mkOption {
            type = lib.types.float;
            default = 51.75;
          };
          longitude = lib.mkOption {
            type = lib.types.float;
            default = -1.25;
          };
          keyboards = lib.mkOption {
            type = lib.types.attrsOf (lib.types.listOf lib.types.str);
            default = {};
          };
          screenshot = lib.mkOption {
            type = lib.types.enum ["noctalia" "grim"];
            default = "noctalia";
            description = ''
              What the screenshot keys use: Noctalia's own tool, or grim with
              slurp and swappy, which are then installed. The commands are in
              modules/hyprland/lua/lib/screenshot.lua.
            '';
          };
          tools = {
            enable = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = ''
                Install `aos hypr`: commands for reading the operation log, choosing
                what the config logs, and explaining a plan. Registered with `aos`
                (modules/base/aos.nix).
              '';
            };
            dev.users = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [config.alexos.owner];
              example = ["shaiikura"];
              description = ''
                Users who also get `aos hypr dev`: relinking the live config to a
                checkout and running the test suites. Defaults to the owner;
                these only make sense where the alexos repository is checked out.
              '';
            };
          };
          log.retentionDays = lib.mkOption {
            type = lib.types.ints.positive;
            default = 7;
            description = ''
              The operation log starts a new file each day (alexos-YYYY-MM-DD.jsonl
              beside alexos.jsonl, in ~/.local/state/hypr). Archives older than this
              many days are deleted by a daily user timer.
            '';
          };
          autostart = lib.mkOption {
            description = ''
              Applications Hyprland launches with the session, by name. A host
              can add entries, change one, or switch one off:

                autostart.spotify.enable = false;
                autostart.signal = { command = "signal-desktop"; workspace = "special:apps silent"; };

              Each entry's final command is `prefix command suffix`, so a wrapper
              (for example `uwsm app --`) or a trailing argument is set once, apart
              from the command itself.
            '';
            default = {};
            type = lib.types.attrsOf (lib.types.submodule {
              options = {
                enable = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = "Whether the application starts with the session.";
                };
                command = lib.mkOption {
                  type = lib.types.str;
                  description = "The command to run.";
                };
                workspace = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = ''
                    Workspace to open it on, in Hyprland's syntax, for example
                    "special:apps silent". Null leaves it where Hyprland puts it.
                  '';
                };
                prefix = lib.mkOption {
                  type = lib.types.str;
                  default = "";
                  description = "Text placed before the command, such as a launcher wrapper.";
                };
                suffix = lib.mkOption {
                  type = lib.types.str;
                  default = "";
                  description = "Text placed after the command, such as trailing arguments.";
                };
                order = lib.mkOption {
                  type = lib.types.int;
                  default = 100;
                  description = "Start order: lower first, ties broken by name.";
                };
              };
            });
          };
          policy = lib.mkOption {
            description = ''
              How Hyprland's events behave on this host. Generated into
              host.lua as `policy` and read by modules/hyprland/lua/policy.lua.
            '';
            default = {};
            type = lib.types.submodule {
              options = {
                primary = lib.mkOption {
                  type = lib.types.enum ["internal" "external"];
                  default = "external";
                  description = ''
                    With two monitors, workspaces 1-5 go on the primary and 6-10 on
                    the other. "internal" keeps them on the laptop panel (eDP-1);
                    "external" moves them to the other monitor.
                  '';
                };
                primaryDesc = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = ''
                    Description prefix of a fixed primary monitor. Wins over `primary`.
                  '';
                };
                repairStale = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = ''
                    Put a monitor that comes up on an empty, out-of-range workspace
                    back on its own range.
                  '';
                };
                dynamicMonitors = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = "Choose modes and positions from the monitors present.";
                };
                automaticBrightness = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = "Follow AC/battery and the sun.";
                };
                brightnessCommand = lib.mkOption {
                  type = lib.types.str;
                  default = "noctalia msg brightness-set '*' {percent}";
                  example = "brightnessctl set {percent}%";
                  description = ''
                    The command that sets the screen brightness. {percent} is
                    replaced by the number (1-100). Change this, and nothing in
                    the Lua, if the tool that sets brightness changes.
                  '';
                };
                monitorRules = lib.mkOption {
                  type = lib.types.listOf (lib.types.attrsOf (lib.types.oneOf [
                    lib.types.bool
                    lib.types.int
                    lib.types.float
                    lib.types.str
                  ]));
                  default = [];
                  description = ''
                    Declarative hl.monitor() rules, applied while the config loads.
                    Hyprland re-evaluates them on every reload and matches them
                    against hotplugged outputs, unlike runtime calls.
                  '';
                };
              };
            };
          };
        };
      };
      default = {};
      description = "Host data used to generate Hyprland's host.lua and devices.lua.";
    };
  };
}
