{
  flake.modules.nixos."user-kuchikopi" = {pkgs, ...}: {
    alexos.users.kuchikopi.firefox = {
      enable = true;
      profiles.kuchikopi = {
        id = 0;
        extensions = with pkgs.nur.repos.rycee.firefox-addons; [
          dashlane
          ublock-origin
          enhancer-for-youtube
          darkreader
        ];
      };
    };
  };
}
