{
  # Secret Service (org.freedesktop.secrets) without a desktop environment.
  #
  # oo7 is a Rust, DE-neutral replacement for gnome-keyring. It is what lets
  # `dcli` (Dashlane) remember its unlock across commands instead of asking for
  # the master password every time. Dashlane stays out of the runtime secrets
  # chain (sops + Infisical); this only removes the prompt for interactive use.
  #
  # The module wires pam_oo7 into the `login` PAM service. The graphical login
  # (noctalia-greeter on greetd) needs nothing extra: the greetd PAM service is
  # `auth substack login` / `session include login`, so it inherits those rules.
  #
  # Auto-unlock needs the keyring password to equal the login password and a
  # password login (a fingerprint/FIDO login hands PAM no password to forward).
  services.oo7.enable = true;
}
