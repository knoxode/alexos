{
  flake.modules.homeManager."fastfetch" = {
    home.file.".config/fastfetch".source = ./../../dotfiles/fastfetch;
  };
}
