{
  flake.modules.homeManager."nvf" = {...}: {
    programs.nvf.settings.vim.languages.r = {
      enable = true;
      lsp.enable = false;
      treesitter.enable = false;
    };
  };
}
