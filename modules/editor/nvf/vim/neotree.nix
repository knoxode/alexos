{
  flake.modules.nixos.common = {...}: {
    programs.nvf = {
      settings.vim = {
        filetree.neo-tree = {
          enable = true;
        };
      };
    };
  };
}
