# System-level zsh wiring (env, PATH setup) required by any user whose
# shell is pkgs.zsh, including root. Per-user configuration is Home-Manager
# (modules/shell/zsh).
{
  flake.modules.nixos."zsh" = {inputs, ...}: {
    home-manager.sharedModules = [inputs.self.modules.homeManager.zsh];
    programs.zsh.enable = true;
  };
}
