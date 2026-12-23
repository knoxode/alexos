{
  flake.modules.nixos.common = {...}: {
    programs.nvf = {
      settings.vim = {
        projects.project-nvim.enable = true;
      };
    };
  };
}
