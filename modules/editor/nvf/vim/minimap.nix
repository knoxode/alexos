{
  flake.modules.nixos.common = {...}: {
    programs.nvf.settings.vim.minimap.minimap-vim = {
      enable = true;
    };
  };
}
