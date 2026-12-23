{
  flake.modules.homeManager."home-base" = {...}: {
    # NixOS defaults EDITOR to nano. Override per user so sops (and other
    # EDITOR users) open the configured editor instead.
    home.sessionVariables = {
      EDITOR = "nvim";
      VISUAL = "nvim";
    };

    xdg.userDirs.createDirectories = true;
  };
}
