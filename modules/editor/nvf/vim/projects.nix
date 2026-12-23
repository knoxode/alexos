{
  flake.modules.homeManager."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        projects.project-nvim.enable = true;
      };
    };
  };
}
