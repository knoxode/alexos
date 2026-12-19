{flakeRoot, ...}: {
  # Consumed by the Home Manager hermes module (modules/home/hermes.nix), whose
  # activation runs as shaiikura, so the secret must be readable by that user.
  sops.secrets."hermes/auth.json" = {
    sopsFile = flakeRoot + /secrets/hermes.yaml;
    key = "hermes_auth_json";
    owner = "shaiikura";
    mode = "0400";
  };
}
