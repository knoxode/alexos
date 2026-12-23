{
  flake.modules.nixos.common = {...}: {
    programs.nvf = {
      settings.vim = {
        telescope.enable = true;
      };
    };
  };
}
