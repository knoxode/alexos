{
  flake.modules.homeManager."user-kuchikopi" = {
    inputs,
    config,
    pkgs,
    ...
  }: {
    # Enable Firefox
    programs.firefox = {
      enable = true;
      package = inputs.firefox.packages.${pkgs.stdenv.hostPlatform.system}.firefox-nightly-bin;
      configPath = "${config.xdg.configHome}/mozilla/firefox";

      profiles = {
        kuchikopi = {
          name = "kuchikopi";
          id = 0;
          isDefault = true;
          extensions.packages = with pkgs; [
            nur.repos.rycee.firefox-addons.dashlane
            nur.repos.rycee.firefox-addons.ublock-origin
            nur.repos.rycee.firefox-addons.enhancer-for-youtube
            nur.repos.rycee.firefox-addons.darkreader
            #nur.repos.rycee.firefox-addons.tabliss
          ];
        };
      };
    };
  };
}
