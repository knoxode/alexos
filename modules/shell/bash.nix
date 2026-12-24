# In /etc rather than wrapped, so that every bash has it: root's, and the ones
# `nix develop` and scripts start by path.
{
  flake.modules.nixos.common = {
    lib,
    pkgs,
    ...
  }: {
    programs = {
      bash = {
        interactiveShellInit = ''
          HISTFILESIZE=100000
          HISTSIZE=10000
          shopt -s histappend extglob globstar checkjobs
          export MANPAGER='nvim +Man!'
        '';
        # After bash-completion. programs.fzf would also load into zsh, which
        # brings its own.
        promptPluginInit = lib.mkAfter ''
          source ${pkgs.fzf}/share/fzf/completion.bash
          source ${pkgs.fzf}/share/fzf/key-bindings.bash
        '';
        promptInit = ''
          eval "$(${lib.getExe pkgs.oh-my-posh} init bash --config ${./zsh/oh-my-posh.toml})"
        '';
      };
      zoxide = {
        enable = true;
        enableZshIntegration = false;
        flags = ["--cmd cd"];
      };
    };
    environment.systemPackages = [pkgs.fzf pkgs.oh-my-posh];
  };
}
