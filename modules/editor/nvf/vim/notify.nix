{
  flake.modules.nixos."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        notify = {
          nvim-notify.enable = true;
        };
      };
    };
  };
}
