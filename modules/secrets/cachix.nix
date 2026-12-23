{
  flake.modules.nixos."sops" = {
    config,
    flakeRoot,
    ...
  }: {
    # Cachix auth token for pushing to alexos.cachix.org from this machine (the
    # CI token is a separate GitHub secret). Read it at the point of use, not
    # into the environment permanently:
    #   CACHIX_AUTH_TOKEN=$(cat /run/secrets/cachix/auth-token) cachix push alexos ...
    # secrets/cachix.yaml is encrypted to every host (see .sops.yaml), so any
    # host can push; it holds a single key, `auth_token`.
    sops.secrets."cachix/auth-token" = {
      sopsFile = flakeRoot + /secrets/cachix.yaml;
      key = "auth_token";
      owner = config.alexos.owner;
      mode = "0400";
    };
  };
}
