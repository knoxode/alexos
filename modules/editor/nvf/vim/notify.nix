{
  flake.modules.nixos.common = {...}: {
    programs.nvf = {
      settings.vim = {
        notify = {
          nvim-notify.enable = true;
        };
      };
    };
  };
}
