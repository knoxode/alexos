{
  flake.modules.homeManager."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        dashboard.dashboard-nvim.enable = false;
        dashboard.alpha.enable = true;
      };
    };
  };
}
