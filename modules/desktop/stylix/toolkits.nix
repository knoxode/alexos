# Theme, fonts and cursor for GTK, Qt and KDE applications, which Stylix also
# sets only through Home Manager. System-wide, so every account and root get
# them; only what a toolkit reads from the home directory alone is linked there.
{
  flake.modules.nixos."stylix" = {
    config,
    inputs,
    lib,
    pkgs,
    ...
  }: let
    inherit (config.lib.stylix) colors;
    inherit (config.stylix) cursor fonts;
    templates = "${inputs.stylix}/modules";
    ini = pkgs.formats.ini {};

    gtkSettings = {
      gtk-theme-name = "adw-gtk3";
      gtk-font-name = "${fonts.sansSerif.name} ${toString fonts.sizes.applications}";
      gtk-cursor-theme-name = cursor.name;
      gtk-cursor-theme-size = cursor.size;
    };
    gtkCss = colors {
      template = builtins.readFile "${templates}/gtk/gtk.css.mustache";
      extension = ".css";
    };

    # "default" is what programs that know no cursor theme by name look up.
    defaultCursor = pkgs.writeTextDir "share/icons/default/index.theme" ''
      [Icon Theme]
      Name=Default
      Comment=Default Cursor Theme
      Inherits=${cursor.name}
    '';

    kvantumTheme = pkgs.runCommandLocal "base16-kvantum" {} ''
      mkdir -p $out
      cp ${colors {
        template = builtins.readFile "${templates}/qt/kvconfig.mustache";
        extension = ".kvconfig";
      }} $out/Base16Kvantum.kvconfig
      cp ${colors {
        template = builtins.readFile "${templates}/qt/kvantum.svg.mustache";
        extension = ".svg";
      }} $out/Base16Kvantum.svg
    '';
    qtct = ini.generate "qtct.conf" {
      Appearance = {
        custom_palette = true;
        standard_dialogs = "default";
        style = "kvantum";
      };
      Fonts = {
        fixed = ''"${fonts.monospace.name},${toString fonts.sizes.applications}"'';
        general = ''"${fonts.sansSerif.name},${toString fonts.sizes.applications}"'';
      };
    };

    # The colour scheme and settings KDE applications read, from Stylix's Home
    # Manager module; without its Plasma parts, which nothing here runs.
    kde =
      (import "${templates}/kde/hm.nix" {
        inherit lib pkgs;
        config = {
          inherit (config) lib;
          stylix =
            config.stylix
            // {
              targets.kde = {
                enable = true;
                useWallpaper = false;
                decorations = "org.kde.breeze";
                decorationTheme = "";
                widgetStyle = "Breeze";
                applicationStyle = "default";
              };
            };
        };
      }).config.content;
    kdeConfig = lib.head kde.xdg.systemDirs.config;
  in {
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        config.files = {
          ".config/gtk-3.0/gtk.css" = gtkCss;
          ".config/gtk-4.0/gtk.css" = gtkCss;
          ".config/Kvantum/Base16Kvantum" = kvantumTheme;
          ".config/Kvantum/kvantum.kvconfig" = ini.generate "kvantum.kvconfig" {General.theme = "Base16Kvantum";};
          ".config/qt5ct/qt5ct.conf" = qtct;
          ".config/qt6ct/qt6ct.conf" = qtct;
        };
      });
    };

    config = {
      environment = {
        systemPackages = [pkgs.adw-gtk3 cursor.package defaultCursor] ++ kde.home.packages;
        sessionVariables.XCURSOR_THEME = cursor.name;
        etc = {
          "xdg/gtk-3.0/settings.ini".source = ini.generate "settings.ini" {Settings = gtkSettings;};
          "xdg/gtk-4.0/settings.ini".source = ini.generate "settings.ini" {Settings = gtkSettings;};
          "xdg/kdeglobals".source = "${kdeConfig}/kdeglobals";
          "xdg/kcminputrc".source = "${kdeConfig}/kcminputrc";
        };
      };

      # Stylix means to set this, but looks the style up under "qtct" while it
      # names the platform "qt5ct", and so sets null.
      qt.style = lib.mkForce "kvantum";

      # Defaults: a value an account set for itself wins.
      programs.dconf.profiles.user.databases = [
        {
          settings."org/gnome/desktop/interface" = {
            color-scheme = "prefer-dark";
            cursor-size = lib.gvariant.mkInt32 cursor.size;
            cursor-theme = cursor.name;
            document-font-name = "${fonts.serif.name} ${toString (fonts.sizes.applications - 1)}";
            font-name = gtkSettings.gtk-font-name;
            gtk-theme = gtkSettings.gtk-theme-name;
            monospace-font-name = "${fonts.monospace.name} ${toString fonts.sizes.applications}";
          };
        }
      ];
    };
  };
}
