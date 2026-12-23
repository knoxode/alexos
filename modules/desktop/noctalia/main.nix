# Settings dump exported from Noctalia. The runtime source of truth is this
# attrset; docs/reference/noctalia-config.md is a manual snapshot.
{
  flake.modules.homeManager."noctalia" = {
    config,
    lib,
    osConfig,
    ...
  }: let
    suspendOnIdle = osConfig.alexos.host.suspendOnIdle;
  in {
    programs.noctalia = {
      enable = true;

      settings = lib.mkForce {
        audio = {
          enable_overdrive = false;
          enable_sounds = false;
          sound_volume = 0.5;
        };
        backdrop = {
          blur_intensity = 0.5;
          enabled = false;
          tint_intensity = 0.30000001192092896;
        };
        bar = {
          order = [
            "widgets"
          ];
          widgets = {
            auto_hide = false;
            background_opacity = 0.5;
            border = "hover";
            border_width = 0.5;
            capsule = false;
            capsule_fill = "surface_variant";
            capsule_opacity = 1.0;
            capsule_padding = 6.0;
            capsule_thickness = 0.7599999904632568;
            center = [
              "group:g2"
            ];
            contact_shadow = false;
            enabled = true;
            end = [
              "tray"
              "notifications"
              "group:g4"
              "group:g3"
              "session"
              "clock"
            ];
            font_weight = 400;
            layer = "top";
            margin_edge = 5;
            margin_ends = 5;
            margin_opposite_edge = 0;
            padding = 14;
            panel_overlap = 1;
            position = "top";
            radius = 25;
            radius_bottom_left = 25;
            radius_bottom_right = 25;
            radius_top_left = 25;
            radius_top_right = 25;
            reserve_space = true;
            scale = 1.100000023841858;
            shadow = true;
            start = [
              "group:g5"
              "group:g1"
            ];
            thickness = 41;
            widget_spacing = 18;
            capsule_group = [
              {
                fill = "surface_variant";
                id = "g1";
                members = [
                  "workspaces"
                ];
                opacity = 1.0;
                padding = 6.0;
              }
              {
                fill = "surface";
                id = "g2";
                members = [
                  "media"
                ];
                opacity = 1.0;
                padding = 6.0;
              }
              {
                border = "";
                fill = "surface_variant";
                id = "g3";
                members = [
                  "volume"
                  "brightness"
                  "battery"
                ];
                opacity = 1.0;
                padding = 6.0;
              }
              {
                fill = "surface_variant";
                id = "g4";
                members = [
                  "network"
                  "bluetooth"
                ];
                opacity = 1.0;
                padding = 6.0;
              }
              {
                fill = "surface_variant";
                id = "g5";
                members = [
                  "control-center"
                  "power_profile"
                  "sysmon"
                  "cpu"
                  "network_rx"
                  "network_tx"
                ];
                opacity = 1.0;
                padding = 6.0;
              }
            ];
          };
        };
        battery = {
          warning_threshold = 10;
        };
        brightness = {
          enable_ddcutil = true;
          ignore_mmids = [];
          minimum_brightness = 0.0;
        };
        calendar = {
          enabled = false;
          refresh_minutes = 15;
        };
        control_center = {
          sidebar = "compact";
          sidebar_section = "compact";
          width = 700;
          shortcuts = [
            {
              type = "wifi";
            }
            {
              type = "bluetooth";
            }
            {
              type = "caffeine";
            }
            {
              type = "nightlight";
            }
            {
              type = "notification";
            }
            {
              type = "power_profile";
            }
          ];
        };
        desktop_widgets = {
          enabled = true;
          schema_version = 2;
          grid = {
            cell_size = 16;
            major_interval = 4;
            visible = true;
          };
        };
        dock = {
          active_monitor_only = false;
          active_opacity = 1.0;
          active_scale = 1.0;
          auto_hide = false;
          background_opacity = 0.8799999952316284;
          cross_axis_padding = 8;
          enabled = false;
          icon_size = 48;
          inactive_opacity = 0.8500000238418579;
          inactive_scale = 0.8500000238418579;
          item_spacing = 6;
          launcher_icon = "grid-dots";
          launcher_position = "none";
          magnification = true;
          magnification_scale = 1.4500000476837158;
          main_axis_padding = 16;
          margin_edge = 8;
          margin_ends = 0;
          pinned = [];
          position = "bottom";
          radius = 16;
          radius_bottom_left = 16;
          radius_bottom_right = 16;
          radius_top_left = 16;
          radius_top_right = 16;
          reserve_space = true;
          shadow = true;
          show_dots = false;
          show_instance_count = true;
          show_running = true;
        };
        hooks = {
          battery_charging = ["aos hypr ipc call power.source ac"];
          battery_discharging = ["aos hypr ipc call power.source battery"];
          battery_percentage_changed = [];
          battery_plugged = ["aos hypr ipc call power.source ac"];
          bluetooth_disabled = [];
          bluetooth_enabled = [];
          colors_changed = [];
          logging_out = [];
          power_profile_changed = [];
          rebooting = [];
          session_locked = [];
          session_unlocked = [];
          shutting_down = [];
          started = [];
          theme_mode_changed = [];
          wallpaper_changed = [];
          wifi_disabled = [];
          wifi_enabled = [];
        };
        idle = {
          behavior_order = [
            "lock"
            "screen-off"
            "suspend"
          ];
          pre_action_fade_seconds = 2.0;
          behavior = {
            "screen-off" = {
              action = "screen_off";
              command = "";
              enabled = true;
              resume_command = "";
              timeout = 60.0;
            };
            lock = {
              action = "lock";
              command = "";
              enabled = true;
              resume_command = "";
              timeout = 300.0;
            };
            "suspend" = {
              action = "suspend";
              command = "";
              enabled = suspendOnIdle;
              resume_command = "";
              timeout = 600.0;
            };
            "lock-and-suspend" = {
              action = "lock_and_suspend";
              enabled = false;
            };
          };
        };
        keybinds = {
          cancel = [
            "Escape"
          ];
          down = [
            "Down"
          ];
          left = [
            "Left"
          ];
          right = [
            "Right"
          ];
          up = [
            "Up"
          ];
          validate = [
            "Return"
            "KP_Enter"
          ];
        };
        location = {
          address = "";
          auto_locate = true;
          sunrise = "";
          sunset = "";
        };
        lockscreen = {
          allow_empty_password = false;
          blur_intensity = 0.09999999403953552;
          blurred_desktop = false;
          enabled = true;
          transition = ["fade"];
          fingerprint = true;
          monitors = [];
          tint_intensity = 0.30000001192092896;
          wallpaper = "";
        };
        lockscreen_widgets = {
          enabled = true;
          schema_version = 2;
          widget_order = [
            "lockscreen-login-box@HDMI-A-1"
            "lockscreen-login-box@eDP-1"
            "lockscreen-widget-0000000000000001"
            "lockscreen-widget-0000000000000002"
            "lockscreen-widget-0000000000000003"
          ];
          grid = {
            cell_size = 64;
            major_interval = 4;
            visible = true;
          };
          widget = {
            "lockscreen-login-box@HDMI-A-1" = {
              box_height = 70.0;
              box_width = 400.0;
              cx = 1720.0;
              cy = 1168.0;
              enabled = true;
              output = "HDMI-A-1";
              rotation = 0.0;
              type = "login_box";
              settings = {
                show_login_button = true;
              };
            };
            "lockscreen-login-box@eDP-1" = {
              box_height = 70.0;
              box_width = 400.0;
              cx = 960.0;
              cy = 957.0;
              enabled = true;
              output = "eDP-1";
              rotation = 0.0;
              type = "login_box";
              settings = {
                show_login_button = true;
              };
            };
            "lockscreen-widget-0000000000000001" = {
              box_height = 378.0703125;
              box_width = 588.66015625;
              cx = 1720.0;
              cy = 528.0;
              enabled = true;
              output = "HDMI-A-1";
              rotation = 0.0;
              type = "clock";
              settings = {
                background = false;
                clock_style = "digital";
                font_family = "JetBrainsMono NF ExtraBold";
              };
            };
            "lockscreen-widget-0000000000000002" = {
              box_height = 160.0;
              box_width = 416.0;
              cx = 1720.0;
              cy = 1312.0;
              enabled = true;
              output = "HDMI-A-1";
              rotation = 0.0;
              type = "weather";
              settings = {
                background = true;
                font_family = "JetBrainsMono NF ExtraBold";
                show_forecast = true;
              };
            };
            "lockscreen-widget-0000000000000003" = {
              box_height = 0.0;
              box_width = 0.0;
              cx = 1720.0;
              cy = 1046.0;
              enabled = true;
              output = "HDMI-A-1";
              rotation = 0.0;
              type = "media_player";
              settings = {
                layout = "horizontal";
              };
            };
          };
        };
        nightlight = {
          enabled = false;
          force = false;
          temperature_day = 6500;
          temperature_night = 4000;
        };
        notification = {
          background_opacity = 0.9700000286102295;
          collapse_on_dismiss = true;
          enable_daemon = true;
          layer = "top";
          monitors = [];
          offset_x = 20;
          offset_y = 8;
          position = "top_right";
          scale = 1.0;
          show_actions = true;
          show_app_name = true;
        };
        osd = {
          background_opacity = 0.9700000286102295;
          monitors = [];
          offset_x = 20;
          offset_y = 8;
          orientation = "horizontal";
          position = "top_center";
          position_vertical = "top_center";
          scale = 1.0;
          kinds = {
            bluetooth = true;
            brightness = true;
            caffeine = true;
            dnd = true;
            keyboard_layout = true;
            lock_keys = true;
            media = true;
            nightlight = true;
            power_profile = true;
            privacy = true;
            volume = true;
            volume_input = true;
            volume_output = true;
            wifi = true;
          };
        };
        plugins = {
          enabled = ["alexos/hypr-layout"];
          source = [
            {
              enabled = true;
              kind = "git";
              location = "https://github.com/noctalia-dev/official-plugins";
              name = "official";
            }
            {
              enabled = true;
              kind = "git";
              location = "https://github.com/noctalia-dev/community-plugins";
              name = "community";
            }
            {
              # Our own plugins, from this repo. A path source is read-only and
              # immutable, which is what Nix-managed plugins want: this is the
              # copy in the store, so a rebuild installs it. (While developing a
              # plugin, add the checkout as a second source by hand instead:
              # noctalia msg plugins source add dev path ~/alexos/modules/hyprland/noctalia-plugins
              # and remove this one's enabled entry, since the id would clash.)
              enabled = true;
              kind = "path";
              location = "${../../hyprland/noctalia-plugins}";
              name = "alexos";
            }
          ];
        };
        shell = {
          app_icon_colorize = false;
          avatar_path = "${config.home.homeDirectory}/.face";
          clipboard_auto_paste = "auto";
          clipboard_confirm_clear_history = true;
          clipboard_enabled = true;
          clipboard_history_max_entries = 100;
          clipboard_image_action_command = "";
          corner_radius_scale = 1.0;
          date_format = "%A, %x";
          disable_mipmaps = false;
          font_family = "Roboto Flex";
          launch_apps_as_systemd_services = false;
          niri_overview_type_to_launch_enabled = false;
          offline_mode = false;
          password_style = "default";
          polkit_agent = false;
          screen_time_enabled = false;
          settings_show_advanced = true;
          setup_wizard_enabled = true;
          shared_gl_context = true;
          show_location = true;
          telemetry_enabled = false;
          time_format = "{:%H:%M}";
          animation = {
            enabled = true;
            speed = 1.0;
          };
          greeter_sync = {
            auto_sync = true;
          };
          mpris = {
            blacklist = [];
          };
          panel = {
            borders = false;
            control_center_placement = "attached";
            floating_offset = 0;
            launcher_placement = "floating";
            open_near_click_clipboard = false;
            open_near_click_control_center = false;
            open_near_click_launcher = false;
            open_near_click_session = false;
            open_near_click_wallpaper = false;
            shadow = false;
            transparency_mode = "glass";
            wallpaper_placement = "attached";
          };
          privacy = {
            cam_filter_regex = "";
            mic_filter_regex = "";
          };
          screen_corners = {
            enabled = false;
            size = 32;
          };
          screenshot = {
            confirm_region = false;
            copy_to_clipboard = true;
            directory = "";
            filename_pattern = "";
            freeze_screen = true;
            pipe_command = "";
            pipe_to_command = false;
            save_to_file = false;
          };
          session = {
            power = {};
            actions = [
              {
                action = "lock";
                command = "";
                countdown_seconds = 0.0;
                enabled = true;
                glyph = "";
                label = "";
                shortcut = "1";
                variant = "default";
              }
              {
                action = "logout";
                command = "";
                countdown_seconds = 0.0;
                enabled = true;
                glyph = "";
                label = "";
                shortcut = "2";
                variant = "default";
              }
              {
                action = "lock_and_suspend";
                command = "";
                countdown_seconds = 0.0;
                enabled = true;
                glyph = "";
                label = "";
                shortcut = "3";
                variant = "default";
              }
              {
                action = "reboot";
                command = "";
                countdown_seconds = 0.0;
                enabled = true;
                glyph = "";
                label = "";
                shortcut = "4";
                variant = "default";
              }
              {
                action = "shutdown";
                command = "";
                countdown_seconds = 0.0;
                enabled = true;
                glyph = "";
                label = "";
                shortcut = "5";
                variant = "destructive";
              }
            ];
          };
          shadow = {
            alpha = 0.550000011920929;
            direction = "down";
          };
        };
        system = {
          monitor = {
            cpu_poll_seconds = 2.0;
            cpu_temp_activity_threshold = 60.0;
            cpu_temp_critical_threshold = 85.0;
            cpu_temp_sensor_path = "";
            cpu_usage_activity_threshold = 50.0;
            cpu_usage_critical_threshold = 90.0;
            disk_poll_seconds = 10.0;
            enabled = true;
            gpu_poll_seconds = 0.0;
            gpu_temp_activity_threshold = 60.0;
            gpu_temp_critical_threshold = 85.0;
            gpu_usage_activity_threshold = 50.0;
            gpu_usage_critical_threshold = 95.0;
            gpu_vram_activity_threshold = 50.0;
            gpu_vram_critical_threshold = 90.0;
            memory_poll_seconds = 2.0;
            net_rx_activity_threshold = 1.0;
            net_rx_critical_threshold = 50.0;
            net_tx_activity_threshold = 1.0;
            net_tx_critical_threshold = 50.0;
            network_poll_seconds = 3.0;
            ram_pct_activity_threshold = 60.0;
            ram_pct_critical_threshold = 90.0;
            swap_pct_activity_threshold = 20.0;
            swap_pct_critical_threshold = 80.0;
          };
        };
        theme = {
          builtin = "Noctalia";
          community_palette = "Oxocarbon";
          custom_palette = "";
          mode = "dark";
          source = "wallpaper";
          wallpaper_scheme = "m3-fruit-salad";
          templates = {
            builtin_ids = ["ghostty"];
            community_ids = [];
            enable_builtin_templates = true;
            enable_community_templates = true;
          };
        };
        wallpaper = {
          directory = "${config.home.homeDirectory}/Pictures/DesktopBackground";
          directory_dark = "";
          directory_light = "";
          edge_smoothness = 0.30000001192092896;
          enabled = true;
          fill_color = "";
          fill_mode = "crop";
          per_monitor_directories = false;
          transition = [
            "disc"
          ];
          transition_duration = 1500.0;
          transition_on_startup = false;
          automation = {
            enabled = true;
            interval_seconds = 180;
            order = "random";
            recursive = true;
          };
        };
        weather = {
          effects = true;
          enabled = true;
          refresh_minutes = 30;
          unit = "metric";
        };
        widget = {
          active_window = {
            icon_size = 14.0;
            max_length = 260.0;
            min_length = 80.0;
            title_scroll = "none";
            type = "active_window";
          };
          clock = {
            capsule = true;
            capsule_fill = "hover";
            capsule_foreground = "on_primary";
            capsule_opacity = 0.8;
            capsule_padding = 9.0;
            format = "{:%H:%M    %d %B %Y}";
            scale = 1.1;
            type = "clock";
          };
          cpu = {
            stat = "ram_used";
            type = "sysmon";
          };
          date = {
            format = "{:%a %d %b}";
            type = "clock";
          };
          input_volume = {
            device = "input";
            type = "volume";
          };
          keyboard_layout = {
            hide_when_single_layout = false;
            type = "keyboard_layout";
          };
          lock_keys = {
            display = "short";
            hide_when_off = false;
            show_caps_lock = true;
            show_num_lock = true;
            show_scroll_lock = false;
            type = "lock_keys";
          };
          media = {
            art_size = 96.0;
            font_weight = 400;
            hide_when_no_media = true;
            max_length = 300;
            min_length = 200;
            title_scroll = "always";
            type = "media";
            actions = {
              scroll_down = "brightness-down * 10";
              scroll_up = "brightness-up * 10";
            };
          };
          network_rx = {
            stat = "net_rx";
            type = "sysmon";
          };
          network_tx = {
            stat = "net_tx";
            type = "sysmon";
          };
          output_volume = {
            device = "output";
            type = "volume";
          };
          ram = {
            stat = "ram_used";
            type = "sysmon";
          };
          spacer = {
            type = "spacer";
          };
          spacer_2 = {
            type = "spacer";
          };
          temp = {
            stat = "cpu_temp";
            type = "sysmon";
          };
          workspaces = {
            font_weight = 700;
            type = "workspaces";
          };
        };
      };
    };
  };
}
