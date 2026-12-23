{
  flake.modules.nixos."bash" = {
    config,
    lib,
    pkgs,
    ...
  }: {
    programs.bash = {
      interactiveShellInit = ''
        HISTFILESIZE=100000
        HISTSIZE=10000
        shopt -s histappend extglob globstar checkjobs
        export MANPAGER='nvim +Man!'
      '';
      promptInit = ''
        eval "$(${lib.getExe pkgs.oh-my-posh} init bash --config ${config.environment.etc."oh-my-posh.toml".source})"
      '';
    };
  };
}
