{
  lib,
  pkgs,
  ...
}: {
  home.packages = with pkgs; [
    awww
    grim
    slurp
    wl-clipboard
    hyprpolkitagent
  ];

  # Installing the agent alone does not start it at login.
  xdg.configFile."systemd/user/hyprland-session.target.wants/hyprpolkitagent.service".source = "${pkgs.hyprpolkitagent}/share/systemd/user/hyprpolkitagent.service";

  # Place Files Inside Home Directory
  wayland.windowManager.hyprland = {
    enable = true;
    configType = "lua";
    systemd.enable = true;
    xwayland = {
      enable = true;
    };
    extraConfig = ''
      -- Hyprland configuration is managed externally.
    '';
  };
  xdg.configFile."hypr/hyprland.lua".enable = lib.mkForce false;
}
