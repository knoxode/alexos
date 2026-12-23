{
  flake.modules.homeManager."yazi" = {pkgs, ...}: {
    programs.yazi = {
      enable = true;
      inherit (import ./_settings.nix) settings;
      inherit (import ./_keymap.nix) keymap;
      shellWrapperName = "y";
      plugins = with pkgs.yaziPlugins; {
        lazygit.package = lazygit;
        full-border = {
          package = full-border;
          setup = true;
        };
        git = {
          package = git;
          setup = true;
        };
        smart-enter = {
          package = smart-enter;
          setup = true;
          settings = {
            open_multi = true;
          };
        };
      };
    };
  };
}
