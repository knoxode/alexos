{
  flake.modules.nixos."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        dashboard.dashboard-nvim.enable = false;
        dashboard.alpha.enable = true;
      };
    };
  };
}
