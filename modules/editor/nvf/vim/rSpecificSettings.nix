{
  flake.modules.nixos.common = {...}: {
    programs.nvf.settings.vim.languages.r = {
      enable = true;
      lsp.enable = false;
      treesitter.enable = false;
    };
  };
}
