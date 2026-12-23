# Only what differs from Noctalia's defaults. Its editor completion comes from
# _settings-type.nix. To take over something changed in the settings window, see
# `noctalia config export`.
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
          action = "screen_off";
          timeout = 60.0;
        };
        lock = {
          action = "lock";
          timeout = 300.0;
        };
        suspend = {
          action = "suspend";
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

    lockscreen = {
      blur_intensity = 0.1;
      transition = ["fade"];
    };

    lockscreen_widgets = {
      enabled = true;
      grid.cell_size = 64;
      widget = {
        "lockscreen-login-box@HDMI-A-1" = {
          type = "login_box";
          output = "HDMI-A-1";
          cx = 1720.0;
          cy = 1168.0;
          box_width = 400.0;
          box_height = 70.0;
          settings.show_login_button = true;
        };
        "lockscreen-login-box@eDP-1" = {
          type = "login_box";
          output = "eDP-1";
          cx = 960.0;
          cy = 957.0;
          box_width = 400.0;
          box_height = 70.0;
          settings.show_login_button = true;
        };
        lockscreen-widget-0000000000000001 = {
          type = "clock";
          output = "HDMI-A-1";
          cx = 1720.0;
          cy = 528.0;
          box_width = 588.66015625;
          box_height = 378.0703125;
          settings = {
            background = false;
            clock_style = "digital";
            font_family = "JetBrainsMono NF ExtraBold";
          };
        };
        lockscreen-widget-0000000000000002 = {
          type = "weather";
          output = "HDMI-A-1";
          cx = 1720.0;
          cy = 1312.0;
          box_width = 416.0;
          box_height = 160.0;
          settings = {
            background = true;
            font_family = "JetBrainsMono NF ExtraBold";
            show_forecast = true;
          };
        };
        lockscreen-widget-0000000000000003 = {
          type = "media_player";
          output = "HDMI-A-1";
          cx = 1720.0;
          cy = 1046.0;
          settings.layout = "horizontal";
        };
      };
    };
  };
}
