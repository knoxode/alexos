# System-level zsh wiring (env, PATH setup) required by any user whose
# shell is pkgs.zsh, including root. Per-user configuration is Home-Manager
# (modules/shell/zsh).
{
  flake.modules.nixos."zsh" = _: {
    programs.zsh.enable = true;
  };
}
