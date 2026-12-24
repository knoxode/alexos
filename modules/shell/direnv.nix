{
  flake.modules.nixos.common.programs.direnv = {
    enable = true;
    # Hide the routine loading/export lines; errors such as a blocked .envrc still show.
    settings.global.log_filter = "^direnv: (loading|export|unloading)";
  };
}
