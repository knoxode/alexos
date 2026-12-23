# The shell of every account and root, with its prompt, completion and tools.
# There are no per-user rc files; a hand-written ~/.zshrc is still read, last.
{
  flake.modules.nixos."zsh" = {
    config,
    lib,
    pkgs,
    ...
  }: {
    environment.etc."oh-my-posh.toml".source = ./oh-my-posh.toml;
    environment.systemPackages = [pkgs.oh-my-posh];

    programs = {
      zsh = {
        enable = true;
        autosuggestions.enable = true;
        syntaxHighlighting.enable = true;
        histSize = 5000;
        histFile = "$HOME/.local/share/zsh/history";
        setOptions = [
          "APPEND_HISTORY"
          "HIST_FCNTL_LOCK"
          "HIST_FIND_NO_DUPS"
          "HIST_IGNORE_ALL_DUPS"
          "HIST_IGNORE_DUPS"
          "HIST_IGNORE_SPACE"
          "HIST_SAVE_NO_DUPS"
          "SHARE_HISTORY"
        ];
        # Emacs keys, although EDITOR is a vi, which zsh would take as a wish for
        # vi keys. Before /etc/zshrc, whose key bindings go to the active keymap.
        shellInit = ''
          if [[ -o interactive ]]; then bindkey -e; fi
        '';
        # First, because fzf and autosuggestions wrap the widgets fzf-tab
        # installs.
        interactiveShellInit = lib.mkBefore ''
          [[ -d ''${HISTFILE:h} ]] || mkdir -p "''${HISTFILE:h}"

          # Without a ~/.zshrc, zsh would greet each new shell with its setup
          # wizard.
          zsh-newuser-install() { :; }

          zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
          zstyle ':completion:*' list-colors "$${s(.:.)LS_COLORS}"
          zstyle ':completion:*' menu no
          zstyle ':fzf-tab:complete:cd:*' fzf-preview 'ls --color $realpath'
          zstyle ':fzf-tab:complete:__zoxide_z:*' fzf-preview 'ls --color $realpath'
          source ${pkgs.zsh-fzf-tab}/share/fzf-tab/fzf-tab.plugin.zsh
        '';
        promptInit = ''
          eval "$(${lib.getExe pkgs.oh-my-posh} init zsh --config ${config.environment.etc."oh-my-posh.toml".source})"
        '';
      };
      fzf = {
        keybindings = true;
        fuzzyCompletion = true;
      };
      zoxide = {
        enable = true;
        flags = ["--cmd cd"];
      };
    };
  };
}
