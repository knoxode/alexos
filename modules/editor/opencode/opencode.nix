{
  flake.modules.homeManager."opencode" = {
    pkgs,
    inputs,
    ...
  }: let
    nixAgent = inputs.nix-agent.packages.${pkgs.stdenv.hostPlatform.system}.default;
  in {
    programs.opencode = {
      enable = true;

      # Keep only the CLI/agent binaries on the wrapped PATH. MCP servers are
      # registered per project (`.opencode/opencode.json`) so projects that do
      # not need them never pay their tool-definition context.
      extraPackages = [pkgs.gh pkgs.mcp-nixos nixAgent];

      # Shared instructions and agents for every host. Project AGENTS.md files
      # still apply on top of this.
      context = ./AGENTS.md;

      agents.reviewer = ./agents/reviewer.md;

      settings = {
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

    # Keep the NixOS MCP helper available outside OpenCode for manual use. The
    # wrapped PATH above is what MCP commands use.
    home.packages = [nixAgent];
  };
}
