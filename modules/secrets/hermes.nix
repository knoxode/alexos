{
  flake.modules.nixos."sops" = {
    config,
    flakeRoot,
    ...
  }: {
    # Consumed by the Home Manager hermes module (modules/home/hermes/hermes.nix), whose
    # activation runs as the owner, so the secrets must be readable by that user.
    sops.secrets."hermes/auth.json" = {
      sopsFile = flakeRoot + /secrets/hermes.yaml;
      key = "hermes_auth_json";
      owner = config.alexos.owner;
      mode = "0400";
    };

    # Individual env-var secrets, rendered together into one dotenv file below.
    # To add another Hermes env secret: add a key to secrets/hermes.yaml, declare
    # it here, and add a `NAME=${placeholder."..."}` line to the template.
    sops.secrets."hermes/discord_bot_token" = {
      sopsFile = flakeRoot + /secrets/hermes.yaml;
      key = "discord_bot_token";
    };

    # Dotenv file merged into ~/.hermes/.env on activation (environmentFiles).
    sops.templates."hermes-env" = {
      owner = config.alexos.owner;
      mode = "0400";
      content = ''
        DISCORD_BOT_TOKEN=${config.sops.placeholder."hermes/discord_bot_token"}
      '';
    };
  };
}
