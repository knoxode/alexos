{
  flake.modules.homeManager."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        filetree.neo-tree = {
          enable = true;
        };
      };
    };
  };
}
