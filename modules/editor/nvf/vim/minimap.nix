{
  flake.modules.homeManager."nvf" = {...}: {
    programs.nvf.settings.vim.minimap.minimap-vim = {
      enable = true;
    };
  };
}
