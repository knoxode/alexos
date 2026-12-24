# Only what differs from Noctalia's defaults; the lock screen is in
# lockscreen.nix. Editor completion comes from _settings-type.nix. To take over
# something changed in the settings window, see `noctalia config export`.
{
  flake.wrappers.noctalia.settings = {
    audio.enable_sounds = false;
    dock.margin_edge = 8;
    brightness.enable_ddcutil = true;
    location.auto_locate = true;
    notification.layer = "top";
    system.monitor.gpu_poll_seconds = 0.0;

    bar.widgets = {
      background_opacity = 0.5;
      border = "hover";
      border_width = 0.5;
      font_weight = 400;
      margin_edge = 5;
      margin_ends = 5;
      radius = 25;
      scale = 1.1;
      thickness = 41;
      widget_spacing = 18;

      start = ["group:g5" "group:g1"];
      center = ["group:g2"];
      end = ["tray" "notifications" "group:g4" "group:g3" "session" "clock"];
      capsule_group = [
        {
          id = "g1";
          fill = "surface_variant";
          members = ["workspaces"];
        }
        {
          id = "g2";
          fill = "surface";
          members = ["media"];
        }
        {
          id = "g3";
          fill = "surface_variant";
          border = "";
          members = ["volume" "brightness" "battery"];
        }
        {
          id = "g4";
          fill = "surface_variant";
          members = ["network" "bluetooth"];
        }
        {
          id = "g5";
          fill = "surface_variant";
          members = ["control-center" "power_profile" "sysmon" "cpu" "network_rx" "network_tx"];
        }
      ];
    };

    widget = {
      clock = {
        capsule = true;
        capsule_fill = "tertiary";
        capsule_foreground = "on_tertiary";
        capsule_opacity = 0.8;
        capsule_padding = 9;
        format = "{:%H:%M    %d %B %Y}";
        scale = 1.1;
      };
      cpu.stat = "ram_used";
      media = {
        art_size = 96.0;
        font_weight = 400;
        hide_when_no_media = true;
        max_length = 300;
        min_length = 200;
        title_scroll = "always";
        actions = {
          scroll_down = "brightness-down * 10";
          scroll_up = "brightness-up * 10";
        };
      };
      workspaces.font_weight = 700;
    };

    shell = {
      font_family = "Roboto Flex";
      greeter_sync.auto_sync = true;
      screenshot.save_to_file = false;
      panel = {
        borders = false;
        floating_offset = 0;
        shadow = false;
        transparency_mode = "glass";
      };
    };

    theme = {
      source = "wallpaper";
      wallpaper_scheme = "m3-fruit-salad";
      templates.builtin_ids = ["ghostty"];
    };

    wallpaper = {
      transition = ["disc"];
      automation = {
        enabled = true;
        interval_seconds = 180;
        recursive = true;
      };
    };

    idle = {
      behavior_order = ["lock" "screen-off" "suspend"];
      behavior = {
        screen-off = {
          # Not Noctalia's own "screen_off", which also runs while someone else uses the
          # machine: switching back would show a black screen until the mouse moves.
          action = "command";
          command = ''[ "$(loginctl show-session "$XDG_SESSION_ID" --property=Active --value)" = no ] || noctalia msg dpms-off'';
          resume_command = "noctalia msg dpms-on";
          timeout = 60.0;
        };
        lock = {
          action = "lock";
          timeout = 300.0;
        };
        suspend = {
          # Not Noctalia's own "suspend", which goes on to ask for a password when
          # refused: a session must not suspend the machine while someone else uses it.
          action = "command";
          command = "systemctl suspend --no-ask-password";
          timeout = 600.0;
        };
      };
    };

    hooks = {
      battery_charging = ["aos hypr ipc call power.source ac"];
      battery_plugged = ["aos hypr ipc call power.source ac"];
      battery_discharging = ["aos hypr ipc call power.source battery"];
    };

    keybinds.validate = ["Return" "KP_Enter"];

    plugins = {
      enabled = ["alexos/hypr-layout"];
      source = [
        {
          name = "official";
          kind = "git";
          location = "https://github.com/noctalia-dev/official-plugins";
        }
        {
          name = "community";
          kind = "git";
          location = "https://github.com/noctalia-dev/community-plugins";
        }
        {
          # Our own plugins, from this repo. A path source is read-only and
          # immutable, which is what Nix-managed plugins want: this is the
          # copy in the store, so a rebuild installs it. (While developing a
          # plugin, add the checkout as a second source by hand instead:
          # noctalia msg plugins source add dev path ~/alexos/modules/hyprland/noctalia-plugins
          # and remove this one's enabled entry, since the id would clash.)
          name = "alexos";
          kind = "path";
          location = "${../../hyprland/noctalia-plugins}";
        }
      ];
    };
  };
}
