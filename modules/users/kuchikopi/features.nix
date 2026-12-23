{
  # Programs an account has to itself, on top of what every account gets. Each
  # also has the wrapper's options here, such as btop.settings.
  flake.modules.nixos.user-kuchikopi.alexos.users.kuchikopi.wrappers = {
    btop.enable = true;
    fastfetch.enable = true;
    opencode.enable = true;
    yazi.enable = true;
  };
}
