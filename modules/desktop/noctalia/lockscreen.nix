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

  # Centred horizontally; `y` is the middle of the widget.
  widgets = {
    clock = {
      y = 528;
      width = 588;
      height = 378;
      settings = {
        background = false;
        clock_style = "digital";
        font_family = "JetBrainsMono NF ExtraBold";
      };
    };
    media_player = {
      # Leaves room for the hint that Noctalia puts above the login box.
      y = 976;
      width = 326;
      height = 140;
      settings.layout = "horizontal";
    };
    login_box = {
      y = 1168;
      width = 400;
      height = 70;
      # The regular one shows media and weather itself, and would cover ours.
      settings.layout = "compact";
    };
    weather = {
      y = 1312;
      width = 416;
      height = 160;
      settings = {
        font_family = "JetBrainsMono NF ExtraBold";
        show_forecast = true;
      };
    };
  };

  place = output: screen: type: widget: let
    scale = screen.height / 1440.0;
  in
    lib.nameValuePair "${type}@${output}" {
      inherit type output;
      inherit (widget) settings;
      cx = screen.width / 2.0;
      cy = widget.y * scale;
      box_width = widget.width * scale;
      box_height = widget.height * scale;
      # Without these, Noctalia adds them itself by saving the whole layout to
      # settings.toml, which then hides every later change made here.
      placement_width = screen.width;
      placement_height = screen.height;
    };
in {
  flake.wrappers.noctalia.settings.lockscreen_widgets = {
    enabled = true;
    grid.cell_size = 64;
    widget = lib.concatMapAttrs (output: screen: lib.mapAttrs' (place output screen) widgets) monitors;
  };
}
