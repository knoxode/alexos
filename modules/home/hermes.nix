{
  flake.modules.homeManager."user-shaiikura" = {
    inputs,
    osConfig,
    pkgs,
    ...
  }: {
    imports = [inputs.hermes-agent.homeManagerModules.default];

    # The hermes CLI on PATH, with HERMES_HOME (~/.hermes) exported to shells.
    programs.hermes-agent.enable = true;

    services.hermes-agent = {
      enable = true;

      # User-level gateway (systemd --user). It also serves the webapp; open it
      # with `hermes webapp`, which signs the browser in with a one-use link.
      gateway.enable = true;

      # Seeds ~/.hermes/auth.json on first activation (preserved across rebuilds).
      # The secret is declared in modules/core/sops/hermes.nix, owned by this user.
      authFile = osConfig.sops.secrets."hermes/auth.json".path;

      # Env-var secrets (e.g. DISCORD_BOT_TOKEN), rendered by a sops template in
      # modules/core/sops/hermes.nix. A runtime path, so nothing enters the store.
      environmentFiles = [osConfig.sops.templates."hermes-env".path];

      # Non-secret env vars (written to ~/.hermes/.env). Discord user IDs allowed to
      # talk to the bot; the token is in sops (modules/core/sops/hermes.nix).
      environment.DISCORD_ALLOWED_USERS = "525709473201913866";

      # The repo copy is the source of truth. Activation copies it over
      # ~/.hermes/SOUL.md on every rebuild, so change it here, never live.
      hermesHomeFiles."SOUL.md" = ./hermes/SOUL.md;

      # No uv: Hermes' own Python (HERMES_PYTHON) covers scripting, and plain
      # `uv run` fails on NixOS. Re-add it if a real need shows up.
      extraPackages = with pkgs; [
        git
      ];

      settings = {
        model = {
          provider = "anthropic";
          default = "claude-sonnet-5-5";
        };
        toolsets = ["all"];
        # Question cards wait for an answer instead of timing out (default is 90 s;
        # 0 or less means unlimited). Any other message cancels a pending card.
        agent.clarify_timeout = 0;
        memory = {
          memory_enabled = true;
          user_profile_enabled = true;
        };
        webapp = {
          enabled = true;
          host = "127.0.0.1";
          port = 9120;
        };
      };
    };
  };
}
