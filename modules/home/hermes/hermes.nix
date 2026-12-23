# Hermes, the owner's personal agent, as a service of the owner's own systemd.
#
# Upstream's NixOS module runs it as a system service and makes its state
# directory (for ~/.hermes, that is the whole home) group-accessible. So this
# takes upstream's shared options and state script, and runs them the way its
# Home Manager module did.
{
  flake.modules.nixos.common = {
    config,
    flakeRoot,
    inputs,
    lib,
    options,
    pkgs,
    ...
  }: let
    cfg = config.services.hermes-agent;
    inherit (config.alexos) owner;
    home = "/home/${owner}";
    hermesHome = "${home}/.hermes";

    common = import "${inputs.hermes-agent}/nix/moduleCommon.nix" {inherit lib;};
    optionPath = "services.hermes-agent";

    setup = pkgs.writeShellScript "hermes-setup" ''
      set -e
      ${common.mkStateScript {
        inherit pkgs cfg hermesHome;
        inherit (cfg) workingDirectory;
        stateDirs = common.stateSubdirs;
        modes = {
          config = "0600";
          env = "0600";
          managed = "0600";
          auth = "0600";
          document = "0600";
        };
      }}
    '';
  in {
    options.services.hermes-agent = common.sharedOptions {
      defaultPackage = inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.default;
      defaultPackageText = lib.literalExpression "hermes-agent.packages.\${system}.default";
      defaultWorkingDirectory = home;
      defaultWorkingDirectoryText = lib.literalExpression "the owner's home";
    };

    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({config, ...}: {
        config.packages = lib.optionals config.owner ([(common.effectivePackage cfg)] ++ cfg.extraPackages);
      }));
    };

    config = {
      assertions =
        common.pluginNameAssertions {inherit cfg optionPath;}
        ++ common.workspaceFilesAssertions {
          inherit cfg optionPath;
          opt = options.services.hermes-agent.workingDirectory;
        };

      sops = {
        # The activation runs as the owner, who must be able to read these.
        secrets."hermes/auth.json" = {
          sopsFile = flakeRoot + /secrets/hermes.yaml;
          key = "hermes_auth_json";
          inherit owner;
          mode = "0400";
        };

        # Individual env-var secrets, rendered together into one dotenv file below.
        # To add another Hermes env secret: add a key to secrets/hermes.yaml, declare
        # it here, and add a `NAME=${placeholder."..."}` line to the template.
        secrets."hermes/discord_bot_token" = {
          sopsFile = flakeRoot + /secrets/hermes.yaml;
          key = "discord_bot_token";
        };

        # Dotenv file merged into ~/.hermes/.env on activation (environmentFiles).
        templates.hermes-env = {
          inherit owner;
          mode = "0400";
          content = ''
            DISCORD_BOT_TOKEN=${config.sops.placeholder."hermes/discord_bot_token"}
          '';
        };
      };

      system.userActivationScripts.hermes = ''
        if [ "$(${pkgs.coreutils}/bin/id -un)" = ${owner} ]; then
          PATH=${lib.makeBinPath [pkgs.coreutils pkgs.findutils]}:$PATH ${setup}
        fi
      '';

      # The gateway. It also serves the webapp; open it with `hermes webapp`,
      # which signs the browser in with a one-use link.
      systemd.user.services.hermes-agent = {
        description = "Hermes Agent Gateway";
        wantedBy = ["default.target"];
        after = ["default.target"];
        unitConfig.ConditionUser = owner;
        environment = common.processEnvironment {inherit hermesHome;};
        path = common.processPath {inherit pkgs cfg;};
        serviceConfig = {
          ExecStart = lib.escapeShellArgs (common.gatewayArgv cfg);
          WorkingDirectory = cfg.workingDirectory;
          Restart = cfg.restart;
          RestartSec = cfg.restartSec;
          UMask = "0077";
          NoNewPrivileges = true;
          PrivateTmp = true;
        };
      };

      services.hermes-agent = {
        # Seeds ~/.hermes/auth.json on first activation (preserved across rebuilds).
        authFile = config.sops.secrets."hermes/auth.json".path;

        # Env-var secrets (e.g. DISCORD_BOT_TOKEN), rendered by the sops template
        # above. A runtime path, so nothing enters the store.
        environmentFiles = [config.sops.templates.hermes-env.path];

        # Non-secret env vars (written to ~/.hermes/.env). Discord user IDs allowed to
        # talk to the bot; the token is in sops.
        environment.DISCORD_ALLOWED_USERS = "525709473201913866";

        # The repo copy is the source of truth. Activation copies it over
        # ~/.hermes/SOUL.md on every rebuild, so change it here, never live.
        hermesHomeFiles."SOUL.md" = ./SOUL.md;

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
  };
}
