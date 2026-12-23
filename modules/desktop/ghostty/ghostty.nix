{config, ...}: let
  inherit (config.flake) wrappers;
in {
  flake.wrappers.ghostty = {
    pkgs,
    wlib,
    ...
  }: {
    imports = [wlib.wrapperModules.ghostty];

    # Its themes, plus the one Noctalia writes to ~/.config/ghostty/themes, which
    # comes first. Without this one, Ghostty would report it missing until then.
    env.GHOSTTY_RESOURCES_DIR = "${pkgs.symlinkJoin {
      name = "ghostty-resources";
      paths = [
        pkgs.ghostty
        (pkgs.writeTextDir "share/ghostty/themes/noctalia" (builtins.readFile ./ghostty-noctalia-theme))
      ];
    }}/share/ghostty";

    settings = {
      ####################################
      #             Theming              #
      ####################################
      theme = "noctalia";
      window-title-font-family = "JetBrainsMono Nerd Font Mono";

      font-family = "JetBrainsMono Nerd Font Mono";
      font-style = "SemiBold";
      font-size = 13;
      adjust-cursor-thickness = 1;
      window-show-tab-bar = "auto";
      gtk-tabs-location = "bottom";
      gtk-titlebar-style = "tabs";
      window-theme = "ghostty";
      gtk-toolbar-style = "raised-border";

      background-opacity = 0.85;

      ####################################
      #         Nice to haves            #
      ####################################

      notify-on-command-finish = "unfocused";
      notify-on-command-finish-action = "notify";

      split-inherit-working-directory = true;
      tab-inherit-working-directory = false;
      window-inherit-working-directory = false;

      shell-integration = "detect";
      shell-integration-features = "ssh-env,cursor,sudo,title,ssh-terminfo";

      quick-terminal-position = "center";
      quick-terminal-size = "50%,50%";
      quick-terminal-animation-duration = 0;

      bell-features = "system,no-audio";
      linux-cgroup = "always";
      confirm-close-surface = false;
      ####################################
      #             Keybinds             #
      ####################################

      keybind = [
        # Unbinds
        "ctrl+shift+f=unbind"
        "ctrl+alt+arrow_left=unbind"
        "ctrl+alt+arrow_right=unbind"
        "ctrl+alt+arrow_up=unbind"
        "ctrl+alt+arrow_down=unbind"
        "ctrl+shift+e=unbind"
        "ctrl+shift+o=unbind"
        "ctrl+shift+t=unbind"
        "ctrl+shift+w=unbind"

        # Move between panes (vim-style)
        "ctrl+shift+h=goto_split:left"
        "ctrl+shift+j=goto_split:bottom"
        "ctrl+shift+k=goto_split:top"
        "ctrl+shift+l=goto_split:right"

        # Splits
        "ctrl+alt+v=new_split:right"
        "ctrl+alt+s=new_split:down"

        "ctrl+shift+t=new_tab"
        "ctrl+q=close_tab"

        # Scrollback selection
        "alt+shift+h=adjust_selection:left"
        "alt+shift+j=adjust_selection:down"
        "alt+shift+k=adjust_selection:up"
        "alt+shift+l=adjust_selection:right"

        # Scrollback movement
        "ctrl+[=scroll_page_up"
        "ctrl+]=scroll_page_down"

        # Tab naming
        "ctrl+n=prompt_tab_title"

        # Moving tabs
        "ctrl+shift+b=move_tab:-1"

        # Resize splits
        "ctrl+alt+h=resize_split:left,20"
        "ctrl+alt+j=resize_split:down,20"
        "ctrl+alt+k=resize_split:up,20"
        "ctrl+alt+l=resize_split:right,20"

        # Quick terminal
        "ctrl+shift+q=toggle_quick_terminal"

        # Search
        "ctrl+shift+f=start_search"
        "alt+n=navigate_search:next"
        "alt+shift+n=navigate_search:previous"
      ];
    };
  };

  # For every account.
  flake.modules.nixos.ghostty = {
    config,
    lib,
    pkgs,
    ...
  }: let
    ghostty = config.wrappers.ghostty.wrapper;
  in {
    imports = [wrappers.ghostty.install];
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        # Not read by the wrapped Ghostty. Noctalia only makes a running Ghostty
        # take new colours when it finds this line here.
        config.files.".config/ghostty/config" = pkgs.writeText "ghostty-config" "theme = noctalia\n";
      });
    };

    config = {
      wrappers.ghostty.enable = true;

      # Its D-Bus activated user service.
      systemd.packages = [ghostty];
      services.dbus.packages = [ghostty];

      # Ghostty injects these itself, but not into a shell inside tmux.
      programs.zsh.interactiveShellInit = ''
        if [[ -r "$GHOSTTY_RESOURCES_DIR"/shell-integration/zsh/ghostty-integration ]]; then
          source "$GHOSTTY_RESOURCES_DIR"/shell-integration/zsh/ghostty-integration
        fi
      '';
      programs.bash.interactiveShellInit = ''
        if [[ -r "''${GHOSTTY_RESOURCES_DIR-}/shell-integration/bash/ghostty.bash" ]]; then
          builtin source "''${GHOSTTY_RESOURCES_DIR}/shell-integration/bash/ghostty.bash"
        fi
      '';
    };
  };
}
