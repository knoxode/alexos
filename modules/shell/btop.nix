{
  flake.modules.nixos."btop" = {
    lib,
    pkgs,
    ...
  }: let
    keyValue = pkgs.formats.keyValue {
      mkKeyValue = lib.generators.mkKeyValueDefault {
        mkValueString = v:
          if lib.isBool v
          then
            if v
            then "True"
            else "False"
          else if lib.isString v
          then ''"${v}"''
          else toString v;
      } " = ";
    };
  in {
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({config, ...}: {
        options.btop = {
          enable = lib.mkEnableOption "btop for this account";
          settings = lib.mkOption {
            inherit (keyValue) type;
            default = {};
            description = "btop.conf.";
          };
          themes = lib.mkOption {
            type = lib.types.attrsOf lib.types.lines;
            default = {};
            description = "Themes by name, for settings.color_theme.";
          };
        };

        config = {
          packages = lib.mkIf config.btop.enable [
            (pkgs.btop.override {
              rocmSupport = true;
              cudaSupport = true;
            })
          ];
          files = lib.mkIf config.btop.enable ({
              ".config/btop/btop.conf" = keyValue.generate "btop.conf" config.btop.settings;
            }
            // lib.mapAttrs' (name: text: {
              name = ".config/btop/themes/${name}.theme";
              value = pkgs.writeText "${name}.theme" text;
            })
            config.btop.themes);
          btop.settings = {
            vim_keys = true;
            rounded_corners = true;
            proc_tree = true;
            show_gpu_info = "on";
            show_uptime = true;
            show_coretemp = true;
            cpu_sensor = "auto";
            show_disks = true;
            only_physical = true;
            io_mode = true;
            io_graph_combined = false;
          };
        };
      }));
    };
  };
}
