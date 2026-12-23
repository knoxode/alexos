{
  flake.modules.nixos."ghostty" = {
    lib,
    pkgs,
    ...
  }: let
    keyValue = pkgs.formats.keyValue {
      listsAsDuplicateKeys = true;
      mkKeyValue = lib.generators.mkKeyValueDefault {} " = ";
    };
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
  in {
    # Ghostty only reads its config from the home directory.
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        config.files.".config/ghostty/config" = keyValue.generate "ghostty-config" settings;
      });
    };

    config = {
      # Its D-Bus activated user service.
      systemd.packages = [pkgs.ghostty];
      services.dbus.packages = [pkgs.ghostty];

      # Noctalia writes the "noctalia" theme once a session runs. Until then,
      # Ghostty would report it missing.
      system.userActivationScripts.ghosttyTheme = ''
        if [ ! -e "$HOME/.config/ghostty/themes/noctalia" ]; then
          ${pkgs.coreutils}/bin/install -Dm644 ${./ghostty-noctalia-theme} "$HOME/.config/ghostty/themes/noctalia"
        fi
      '';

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
