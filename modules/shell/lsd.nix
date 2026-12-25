# ls with icons and colours, also in the previews of completions.
{
  flake.wrappers.zsh = {
    pkgs,
    lib,
    ...
  }: let
    lsd = lib.getExe pkgs.lsd;
  in {
    zshAliases = {
      ls = lsd;
      ll = "ls -la";
      lt = "ls -lat";
    };
    zshrc.content = ''
      zstyle ':fzf-tab:complete:cd:*' fzf-preview '${lsd} --color=always --icon=always $realpath'
      zstyle ':fzf-tab:complete:__zoxide_z:*' fzf-preview '${lsd} --color=always --icon=always $realpath'
    '';
  };

  # For its completion and man page.
  flake.modules.nixos.common = {pkgs, ...}: {
    environment.systemPackages = [pkgs.lsd];
  };
}
