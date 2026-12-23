{
  flake.modules.nixos."programs" = {...}: {
    programs = {
      direnv.enable = true;
      direnv.nix-direnv.enable = true;
      # Hide the routine loading/export lines; errors such as a blocked .envrc still show.
      direnv.settings.global.log_filter = "^direnv: (loading|export|unloading)";
      hyprland = {
        enable = true;
      };
    };
  };
}
