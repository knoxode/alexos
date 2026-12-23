{
  flake.modules.nixos."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        autopairs.nvim-autopairs.enable = true;
      };
    };
  };
}
