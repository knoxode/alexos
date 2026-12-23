{
  flake.modules.nixos."yazi" = {
    lib,
    options,
    pkgs,
    ...
  }: let
    yazi = options.programs.yazi;
  in {
    # programs.yazi is one configuration for the whole system. The same options,
    # per account.
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({config, ...}: {
        options.yazi = {
          enable = lib.mkEnableOption "yazi for this account";
          settings = lib.mkOption {inherit (yazi.settings) type default description;};
          plugins = lib.mkOption {inherit (yazi.plugins) type default description;};
        };

        config = {
          packages = lib.mkIf config.yazi.enable [
            (pkgs.yazi.override {
              inherit (config.yazi) settings plugins;
              initLua = ./init.lua;
            })
          ];
          yazi = {
            settings = {
              yazi = (import ./_settings.nix).settings;
              inherit (import ./_keymap.nix) keymap;
            };
            plugins = {
              inherit (pkgs.yaziPlugins) lazygit full-border git smart-enter;
            };
          };
        };
      }));
    };

    # `y` starts yazi and leaves the shell in the directory it was closed in.
    config.environment.interactiveShellInit = ''
      if command -v yazi >/dev/null; then
        y() {
          local tmp cwd
          tmp="$(mktemp -t "yazi-cwd.XXXXX")"
          command yazi "$@" --cwd-file="$tmp"
          if cwd="$(<"$tmp")" && [ -n "$cwd" ] && [ "$cwd" != "$PWD" ]; then
            builtin cd -- "$cwd"
          fi
          command rm -f -- "$tmp"
        }
      fi
    '';
  };
}
