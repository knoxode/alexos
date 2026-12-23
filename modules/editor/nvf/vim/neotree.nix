{
  flake.modules.nixos."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        filetree.neo-tree = {
          enable = true;
        };
      };
    };
  };
}
