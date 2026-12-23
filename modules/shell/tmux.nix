{
  flake.modules.nixos."tmux" = {pkgs, ...}: {
    programs.tmux = {
      enable = true;
      keyMode = "vi";
      plugins = with pkgs.tmuxPlugins; [
        sensible
        vim-tmux-navigator
        catppuccin
        tokyo-night-tmux
      ];
      # Plugin settings, which they read when they start.
      extraConfigBeforePlugins = ''
        set -g default-shell "${pkgs.zsh}/bin/zsh"
        set -g mouse on

        unbind C-b
        set -g prefix C-Space
        bind C-Space send-prefix

        bind h select-pane -L
        bind j select-pane -D
        bind k select-pane -U
        bind l select-pane -R

        set -g @catppuccin_flavour 'mocha'

        set -g @tokyo-night-tmux_show_datetime 0
        set -g @tokyo-night-tmux_show_path 1
        set -g @tokyo-night-tmux_path_format relative
        set -g @tokyo-night-tmux_window_id_style dsquare
        set -g @tokyo-night-tmux_show_git 0
      '';
      extraConfig = ''
        set-option -sg escape-time 10
        set-option -g focus-events on
        set-option -g default-terminal "screen-256color"
        set-option -sa terminal-overrides ",xterm*:Tc"

        set -g base-index 1
        set -g pane-base-index 1
        set-window-option -g pane-base-index 1
        set-option -g renumber-windows on

        # Use Alt-arrow keys without prefix key to switch panes
        bind -n M-Left select-pane -L
        bind -n M-Right select-pane -R
        bind -n M-Up select-pane -U
        bind -n M-Down select-pane -D

        # Shift arrow to switch windows
        bind -n S-Left  previous-window
        bind -n S-Right next-window

        # Shift Alt vim keys to switch windows
        bind -n M-H previous-window
        bind -n M-L next-window

        # Change resize to prefix + Ctrl-h/j/k/l
        bind-key -r C-h resize-pane -L 5
        bind-key -r C-j resize-pane -D 5
        bind-key -r C-k resize-pane -U 5
        bind-key -r C-l resize-pane -R 5
      '';
    };
  };
}
