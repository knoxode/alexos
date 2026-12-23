{
  flake.modules.homeManager."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        notify = {
          nvim-notify.enable = true;
        };
      };
    };
  };
}
