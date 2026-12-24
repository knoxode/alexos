{
  config,
  lib,
  ...
}: let
  inherit (config.flake) wrappers;
in {
  flake.wrappers.tmux = {
    pkgs,
    wlib,
    ...
  }: {
    imports = [wlib.wrapperModules.tmux];
    # Our zsh, with its own config, wherever tmux runs.
    shell = lib.mkDefault (lib.getExe (wrappers.zsh.wrap {inherit pkgs;}));
    prefix = "C-Space";
    modeKeys = "vi";
    statusKeys = "vi";
    terminal = "screen-256color";
    terminalOverrides = ",xterm*:Tc";
    # tmux's own defaults, which the wrapper would change.
    clock24 = false;
    updateEnvironment = [];
    allowPassthrough = false;
    disableConfirmationPrompt = false;

    plugins = with pkgs.tmuxPlugins; [
      {plugin = sensible;}
      {plugin = vim-tmux-navigator;}
      {plugin = catppuccin;}
      {plugin = tokyo-night-tmux;}
    ];
    # Plugin settings, which they read when they start.
    configBefore = ''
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
    configAfter = ''
      set-option -g focus-events on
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

  # For every account and root.
  flake.modules.nixos.common = {config, ...}: {
    imports = [wrappers.tmux.install];
    wrappers.tmux = {
      enable = true;
      shell = lib.getExe config.wrappers.zsh.wrapper;
    };
  };
}
