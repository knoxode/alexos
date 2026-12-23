{
  flake.modules.nixos.common = {...}: {
    programs.nvf = {
      settings.vim = {
        dashboard.dashboard-nvim.enable = false;
        dashboard.alpha.enable = true;
      };
    };
  };
}
