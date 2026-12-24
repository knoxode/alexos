{
  flake.wrappers.yazi = {
    pkgs,
    wlib,
    ...
  }: {
    imports = [wlib.wrapperModules.yazi];
    settings = {
      yazi = (import ./_settings.nix).settings;
      inherit (import ./_keymap.nix) keymap;
    };
    plugins = {
      inherit (pkgs.yaziPlugins) lazygit full-border git smart-enter;
    };
    initLua = ./init.lua;
    # What the plugins call.
    runtimePkgs = [pkgs.git pkgs.lazygit];
  };

  # `y` starts yazi and leaves the shell in the directory it was closed in.
  flake.modules.nixos.common.environment.interactiveShellInit = ''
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
}
