{
  flake.modules.homeManager."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        autopairs.nvim-autopairs.enable = true;
      };
    };
  };
}
