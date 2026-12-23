{
  # Programs an account has to itself, on top of what every account gets.
  flake.modules.nixos."user-shaiikura".alexos.users.shaiikura = {
    btop.enable = true;
    fastfetch.enable = true;
    opencode.enable = true;
    yazi.enable = true;
  };
}
