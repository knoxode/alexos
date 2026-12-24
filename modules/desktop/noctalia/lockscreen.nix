# The lock screen: one layout, for whichever screens are connected.
#
# Noctalia has no "all monitors" setting: each widget names one output and gives its
# position in that monitor's pixels. So the layout is written once here, for a screen
# 2560x1440, and plugins/lockscreen/layout.luau places a copy on every connected screen.
let
  text = format: color: font_family: {
    inherit format color font_family;
    background = false;
    center_text = true;
  };

  # `left` or `right` is the distance from that edge to the middle of the widget,
  # and `y` the distance from the top.
  widgets = {
    clock = {
      type = "alexos/lockscreen:clock";
      left = 400;
      y = 570;
      width = 500;
      height = 720;
      settings.background = false;
    };
    date = {
      type = "clock";
      left = 400;
      y = 990;
      width = 520;
      height = 60;
      settings = text "{:%A, %d %B}" "on_surface" "Roboto Flex";
    };
    # The gap above leaves room for "Caps Lock is on" and wrong-password messages.
    login = {
      type = "login_box";
      left = 400;
      y = 1130;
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
    switch-user = {
      type = "alexos/lockscreen:switch-user";
      left = 400;
      y = 1215;
      width = 220;
      height = 50;
      settings.background = false;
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
    # Bars that move with the music, around the album cover of `record`. Noctalia stacks
    # widgets by name, so this must sort before `record` or it takes the cover's clicks.
    bars = {
      type = "fancy_audio_visualizer";
      right = 380;
      y = 940;
      width = 640;
      height = 640;
      settings = {
        visualization_mode = "bars";
        inner_diameter = 1.0;
        sensitivity = 0.8;
        secondary_color = "tertiary";
      };
    };
    record = {
      type = "alexos/lockscreen:record";
      right = 380;
      y = 1043;
      width = 640;
      height = 560;
      settings.background = false;
    };
  };
in {
  flake.wrappers.noctalia.settings = {
    lockscreen = {
      blur_intensity = 0.0;
      tint_intensity = 0.45;
      transition = ["fade"];
    };
    # Our own widgets (clock, record and switch-user), and the placement of all of them.
    plugins = {
      enabled = ["alexos/lockscreen"];
      source = [
        {
          name = "alexos-lockscreen";
          kind = "path";
          location = "${./plugins}";
        }
      ];
    };
    plugin_settings."alexos/lockscreen".layout = builtins.toJSON widgets;
  };
}
