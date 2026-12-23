{
  # Programs an account has to itself, on top of what every account gets.
  flake.modules.nixos."user-kuchikopi".alexos.users.kuchikopi = {
    btop.enable = true;
    fastfetch.enable = true;
    opencode.enable = true;
    yazi.enable = true;
  };
}
