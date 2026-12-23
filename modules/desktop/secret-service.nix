{
  flake.modules.nixos."secret-service" = {
    # Secret Service without a desktop (oo7), so dcli keeps its unlock instead of
    # asking for the master password. greetd includes the login PAM service, so
    # the greeter unlocks it too. Needs a password login and keyring pass = login pass.
    services.oo7.enable = true;
  };
}
