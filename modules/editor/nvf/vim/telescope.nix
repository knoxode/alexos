{
  flake.modules.homeManager."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        telescope.enable = true;
      };
    };
  };
}
