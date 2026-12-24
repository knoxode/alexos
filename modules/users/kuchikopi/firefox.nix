{
  flake.modules.nixos.user-kuchikopi = {lib, ...}: {
    alexos.users.kuchikopi.firefox = {
      enable = true;
      profiles.kuchikopi.id = 0;
      # normal_installed: installed for the account, which can still turn them off.
      policies.ExtensionSettings =
        lib.mapAttrs (_: short: {
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/${short}/latest.xpi";
          installation_mode = "normal_installed";
        }) {
          "addon@darkreader.org" = "darkreader";
          "enhancerforyoutube@maximerf.addons.mozilla.org" = "enhancer-for-youtube";
          "jetpack-extension@dashlane.com" = "dashlane";
          "uBlock0@raymondhill.net" = "ublock-origin";
        };
    };
  };
}
