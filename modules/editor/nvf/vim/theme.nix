{
  flake.modules.nixos.common = {...}: {
    programs.nvf.settings.vim.theme = {
      enable = true;
      name = "catppuccin";
      style = "mocha";
      transparent = true;
    };
  };
}
