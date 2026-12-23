{
  flake.modules.homeManager."grim" = {
    home.file.".config/grim/".source = ./../../dotfiles/grim;
  };
}
