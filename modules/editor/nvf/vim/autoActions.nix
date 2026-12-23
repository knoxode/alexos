{
  flake.modules.nixos.common = {...}: {
    programs.nvf = {
      settings.vim = {
        autopairs.nvim-autopairs.enable = true;
      };
    };
  };
}
