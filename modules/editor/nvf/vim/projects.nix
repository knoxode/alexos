{
  flake.modules.nixos."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        projects.project-nvim.enable = true;
      };
    };
  };
}
