{inputs, ...}: let
  # On our nixpkgs, sharing Python and fastmcp with mcp-nixos. fastmcp does not
  # work with mcp 2 yet; this is how nixpkgs's mcp-nixos gets around it.
  nixAgentFor = pkgs:
    inputs.nix-agent.packages.${pkgs.stdenv.hostPlatform.system}.default.overridePythonAttrs {
      propagatedBuildInputs = [
        (pkgs.python3Packages.overrideScope (final: _: {mcp = final.mcp_1;})).fastmcp
      ];
      # Gives the server 5 s to restart and report a finished job, but one start
      # alone can take that long while the machine is busy building.
      disabledTests = ["test_mcp_reconnect_retrieves_build_after_server_restart"];
    };
in {
  flake.wrappers.opencode = {
    pkgs,
    wlib,
    ...
  }: {
    imports = [wlib.wrapperModules.opencode];

    # Keep only the CLI/agent binaries on the wrapped PATH. MCP servers are
    # registered per project (`.opencode/opencode.json`) so projects that do
    # not need them never pay their tool-definition context.
    runtimePkgs = [pkgs.gh pkgs.mcp-nixos (nixAgentFor pkgs)];

    settings = {
      "$schema" = "https://opencode.ai/config.json";

      model = "openrouter/deepseek/deepseek-v4.1-flash-1017";

      providers.openrouter = {
        env = ["OPENROUTER_API_KEY"];

        models = {
          "deepseek/deepseek-v4.1-flash-1017" = {};
          "z-ai/glm-5.3-flash" = {};
          "minimax/minimax-m3.1-flash" = {};
          "deepseek/deepseek-v4-flash-0731" = {};
          "qwen/qwen3.8-27b" = {};
        };
      };

      # Subagents inherit the default model. Pin it explicitly so a future
      # default change does not silently make background work more expensive.
      agents = {
        explore = {
          model = "openrouter/deepseek/deepseek-v4.1-flash-1017";
          steps = 8;
        };
        general = {
          model = "openrouter/deepseek/deepseek-v4.1-flash-1017";
          steps = 16;
        };
      };

      # Give multi-step work a visible plan, but keep nesting at one level so
      # a background task cannot multiply itself.
      experimental = {
        todo = true;
        subagent_depth = 1;
      };

      # Production actions still need a human. Keep the prompt at the tool
      # layer as a backstop to the repository AGENTS.md rules.
      permissions = [
        {
          action = "shell";
          resource = "*gh pr merge *";
          effect = "ask";
        }
        {
          action = "shell";
          resource = "*hl deploy *";
          effect = "ask";
        }
        {
          action = "shell";
          resource = "*hl apply *";
          effect = "ask";
        }
        {
          action = "shell";
          resource = "*docker stack deploy *";
          effect = "ask";
        }
      ];

      compaction = {
        auto = true;
        keep.tokens = 15000;
        buffer = "15%";
      };

      tool_output = {
        max_lines = 2000;
        max_bytes = 51200;
      };

      # MCP servers are intentionally not registered globally. A server's tool
      # definitions are loaded in every project, whether or not the project
      # needs them, and a global GitHub server competes with the cheaper `gh`
      # CLI + skill already used by the repositories here.
      #
      # Each repository declares the servers it needs in
      # `.opencode/opencode.json`, for example:
      #
      #   { "mcp": { "servers": {
      #       "nixos": { "type": "local", "command": ["mcp-nixos"] }
      #   } } }
      #
      # This repository's own set is in `.opencode/opencode.json`.
    };
  };

  flake.modules.nixos.common = {
    lib,
    pkgs,
    ...
  }: {
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({config, ...}: {
        config = lib.mkIf config.wrappers.opencode.enable {
          # The NixOS MCP helper is also useful outside OpenCode.
          packages = [(nixAgentFor pkgs)];

          # Shared instructions and agents for every host, which OpenCode only
          # reads from the home directory. Project AGENTS.md files still apply on
          # top of this.
          files = {
            ".config/opencode/AGENTS.md" = ./AGENTS.md;
            ".config/opencode/agents/reviewer.md" = ./agents/reviewer.md;
          };
        };
      }));
    };
  };
}
