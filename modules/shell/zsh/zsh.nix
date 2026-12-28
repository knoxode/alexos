# The shell of every account and root, with its prompt, completion and tools.
# Its config is built in: ~/.zshrc is not read.
{
  config,
  lib,
  ...
}: let
  inherit (config.flake) wrappers;
in {
  flake.wrappers.zsh = {
    pkgs,
    wlib,
    ...
  }: {
    imports = [wlib.wrapperModules.zsh];
    hmSessionVariables = null;
    # What this config calls.
    runtimePkgs = with pkgs; [carapace coreutils direnv fzf oh-my-posh zoxide];

    zshrc.content = ''
      # Emacs keys, although EDITOR is a vi, which zsh would take as a wish for
      # vi keys. First, because the key bindings below go to the active keymap.
      bindkey -e
      source ${pkgs.path + "/nixos/modules/programs/zsh/zinputrc"}

      setopt APPEND_HISTORY HIST_FCNTL_LOCK HIST_FIND_NO_DUPS HIST_IGNORE_ALL_DUPS \
        HIST_IGNORE_DUPS HIST_IGNORE_SPACE HIST_SAVE_NO_DUPS SHARE_HISTORY
      SAVEHIST=5000
      HISTSIZE=5000
      HISTFILE=$HOME/.local/share/zsh/history
      [[ -d ''${HISTFILE:h} ]] || mkdir -p "''${HISTFILE:h}"

      # Not in ZDOTDIR, which is in the store. One for each set of completions:
      # compinit only counts files, so after a rebuild it would keep an old cache.
      ZSH_COMPDUMP="''${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompdump-$(print -r -- ''${fpath:A} | cksum | cut -d' ' -f1)"
      if [[ ! -e $ZSH_COMPDUMP ]]; then
        mkdir -p "''${ZSH_COMPDUMP:h}"
        rm -f "''${ZSH_COMPDUMP:h}"/zcompdump-*(Nmw+4)
      fi
      autoload -U compinit && compinit -d "$ZSH_COMPDUMP"
      # These only register themselves when first run, so the first Tab would do nothing.
      for f in _sops _nom-build _nom-shell; do
        (( $+functions[$f] )) && $f
      done
      unset f
      # Except where the program's own knows more: page names, flake outputs, packages.
      # Unfiltered, so that the matcher-list below decides for its commands too.
      export CARAPACE_UNFILTERED=1 CARAPACE_MATCH=1
      source <(CARAPACE_EXCLUDES=man,nix,nix-shell carapace _carapace zsh)

      eval "$(${pkgs.coreutils}/bin/dircolors -b)"
      zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*' 'l:|=* r:|=*'
      zstyle ':completion:*' list-colors "''${(s.:.)LS_COLORS}"
      zstyle ':completion:*' menu no

      # fzf-tab first: autosuggestions and fzf wrap the widgets it installs.
      source ${pkgs.zsh-fzf-tab}/share/fzf-tab/fzf-tab.plugin.zsh
      source ${pkgs.zsh-autosuggestions}/share/zsh-autosuggestions/zsh-autosuggestions.zsh
      source ${pkgs.fzf}/share/fzf/completion.zsh
      source ${pkgs.fzf}/share/fzf/key-bindings.zsh
      source ${pkgs.zsh-syntax-highlighting}/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
      eval "$(zoxide init zsh --cmd cd)"
      # The hosts already do this, with nix-direnv, in /etc/zshrc.
      (( $+functions[_direnv_hook] )) || eval "$(direnv hook zsh)"

      # nix-shell and nix develop open this shell instead of bash.
      source <(${lib.getExe pkgs.any-nix-shell} zsh)

      # Not where the prompt cannot be drawn, such as TRAMP.
      if [[ $TERM != dumb ]]; then
        eval "$(oh-my-posh init zsh --config ${./oh-my-posh.toml})"
      fi
    '';
  };

  flake.modules.nixos.common = {config, ...}: {
    imports = [wrappers.zsh.install];

    # Over the plain zsh of programs.zsh: /run/current-system/sw/bin/zsh is the
    # accounts' login shell.
    environment.systemPackages = [(lib.hiPrio config.wrappers.zsh.wrapper)];

    # /etc/zshrc comes before the wrapper's own and only has what other modules
    # add, such as the aliases and direnv.
    programs.zsh = {
      enable = true;
      enableGlobalCompInit = false;
      enableLsColors = false;
      promptInit = "";
    };
  };
}
