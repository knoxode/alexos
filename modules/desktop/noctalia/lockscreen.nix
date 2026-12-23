# The lock screen: one layout, repeated on every monitor.
#
# Noctalia has no "all monitors" setting: each widget names one output and gives the
# position of its centre in that monitor's pixels. So the layout is written once, for
# a screen 1440 pixels high, and scaled to each monitor listed here.
{lib, ...}: let
  monitors = {
    HDMI-A-1 = {
      width = 3440;
      height = 1440;
    };
    eDP-1 = {
      width = 1920;
      height = 1080;
    };
  };

  text = format: color: font_family: {
    inherit format color font_family;
    background = false;
    center_text = true;
  };
  digits = "JetBrainsMono NF ExtraBold";

  # `left` or `right` is the distance from that edge to the middle of the widget,
  # and `y` the distance from the top.
  widgets = {
    hours = {
      type = "clock";
      left = 400;
      y = 390;
      width = 560;
      height = 520;
      settings = text "{:%H}" "primary" digits;
    };
    minutes = {
      type = "clock";
      left = 400;
      y = 750;
      width = 560;
      height = 520;
      settings = text "{:%M}" "on_surface" digits;
    };
    date = {
      type = "clock";
      left = 400;
      y = 990;
      width = 520;
      height = 60;
      settings = text "{:%A, %d %B}" "on_surface" "Roboto Flex";
    };
    login = {
      type = "login_box";
      left = 400;
      y = 1100;
      width = 520;
      height = 70;
      settings = {
        layout = "compact";
        show_unlock_hint = false;
        background_opacity = 0.55;
        background_radius = 24;
        input_radius = 16;
      };
    };
    weather = {
      type = "weather";
      right = 330;
      y = 190;
      width = 420;
      height = 150;
      settings = {
        background = false;
        font_family = "Roboto Flex";
        show_forecast = true;
      };
    };
    media = {
      type = "media_player";
      right = 330;
      y = 1180;
      width = 420;
      height = 160;
      settings = {
        album_art_background = true;
        background_radius = 24;
        hide_when_no_media = true;
      };
    };
  };

  place = output: screen: name: widget: let
    scale = screen.height / 1440.0;
  in
    lib.nameValuePair "${name}@${output}" {
      inherit output;
      inherit (widget) type settings;
      cx =
        if widget ? left
        then widget.left * scale
        else screen.width - widget.right * scale;
      cy = widget.y * scale;
      box_width = widget.width * scale;
      box_height = widget.height * scale;
      # Without these, Noctalia adds them itself by saving the whole layout to
      # settings.toml, which then hides every later change made here.
      placement_width = screen.width;
      placement_height = screen.height;
    };
in {
  flake.wrappers.noctalia.settings = {
    lockscreen = {
      blur_intensity = 0.0;
      tint_intensity = 0.45;
      transition = ["fade"];
    };
    lockscreen_widgets = {
      enabled = true;
      grid.cell_size = 64;
      widget = lib.concatMapAttrs (output: screen: lib.mapAttrs' (place output screen) widgets) monitors;
    };
  };
}
