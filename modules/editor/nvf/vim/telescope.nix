{
  flake.modules.nixos."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        telescope.enable = true;
      };
    };
  };
}
