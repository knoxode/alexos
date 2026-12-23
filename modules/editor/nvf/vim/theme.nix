{
  flake.modules.nixos."nvf" = {...}: {
    programs.nvf.settings.vim.theme = {
      enable = true;
      name = "catppuccin";
      style = "mocha";
      transparent = true;
    };
  };
}
