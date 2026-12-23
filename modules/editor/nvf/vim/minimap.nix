{
  flake.modules.nixos."nvf" = {...}: {
    programs.nvf.settings.vim.minimap.minimap-vim = {
      enable = true;
    };
  };
}
