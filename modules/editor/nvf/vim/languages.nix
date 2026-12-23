{
  flake.modules.nixos.common = {
    lib,
    pkgs,
    config,
    ...
  }: let
    repoRoot = config.alexos.repoRoot;
    nextflowLanguageServer = pkgs.fetchurl {
      url = "https://github.com/nextflow-io/language-server/releases/download/v26.04.5/language-server-all.jar";
      hash = "sha256-fB9Uq7RRMKanyh891dfI+RS0GdNo11kylBJLVkVdzMo=";
    };
  in {
    programs.nvf = {
      settings.vim = {
        filetype = {
          extension.nf = "nextflow";
          filename."nextflow.config" = "nextflow";
          pattern.".*%.config" = lib.generators.mkLuaInline ''
            function(path)
              if vim.fs.root(path, "nextflow.config") then return "nextflow" end
            end
          '';
        };
        spellcheck = {
          enable = true;
          languages = ["en"];
          # Alias'd to dirtyTalk in the manual
          programmingWordlist.enable = true;
          extraSpellWords = {
            "en.utf-8" = [
              "nvf"
            ];
          };
          ignoredFiletypes = [
            "toggleterm"
            "gitcommit"
            "text"
          ];
        };

        diagnostics = {
          nvim-lint.linters = {
            luacheck = {
              args = [
                "--formatter"
                "plain"
                "--codes"
                "--ranges"
                "--read-globals"
                "hl"
                "-"
              ];
            };
          };
        };

        lsp = {
          enable = true;
          formatOnSave = true;
          lspkind.enable = false;
          lightbulb.enable = true;
          lspsaga.enable = false;
          trouble = {
            enable = true;
            # A centred float hides the buffer you are jumping into. Use a
            # right-hand vertical split instead: the code stays visible and
            # q/<esc> closes it, <cr> jumps, <c-s>/<c-v> jump into a split.
            setupOpts.win = {
              type = "split";
              position = "right";
              # Fraction of the editor width, so it adapts to monitor size
              # (~60 columns on a 200-column terminal).
              size = 0.3;
            };
          };
          lspSignature.enable = false; # conflicts with blink in maximal
          otter-nvim.enable = true;
          nvim-docs-view.enable = true;
          servers = {
            harper.enable = true;
            nextflow = {
              enable = true;
              cmd = [
                "${pkgs.jdk21_headless}/bin/java"
                "-jar"
                "${nextflowLanguageServer}"
              ];
              filetypes = ["nextflow"];
              root_markers = ["nextflow.config" ".git"];
              # The 26.04 server initializes indexing after receiving these settings.
              settings.nextflow.files.exclude = [
                ".git"
                ".nf-test"
                "work"
              ];
            };
            lua-language-server = {
              settings = {
                Lua = {
                  runtime.version = "Lua 5.4";
                  workspace.library = [
                    "${pkgs.hyprland}/share/hypr/stubs"
                    "${repoRoot}/modules/hyprland/lua"
                    # Neovim `vim.*` API stubs, for the Lua in modules/editor/nvf/lua.
                    "${config.programs.nvf.settings.vim.package}/share/nvim/runtime/lua"
                    "${repoRoot}/modules/editor/nvf/lua"
                  ];
                  diagnostics = {
                    globals = [
                      "hl"
                      # Noctalia calls these by name at the global scope.
                      "OnBatteryHook"
                      "OnACHook"
                    ];
                  };
                };
              };
            };
          };

          presets = {
            harper.enable = true;
            tailwindcss-language-server.enable = true;
          };
        };

        languages = {
          enableFormat = true;
          enableTreesitter = true;
          enableExtraDiagnostics = true;
          bash.enable = true;
          nix = {
            enable = true;
            lsp.servers = ["nixd"];
          };
          clang.enable = true;
          zig.enable = false;
          python.enable = true;
          markdown = {
            enable = true;
            extensions = {
              render-markdown-nvim = {
                enable = true;
                setupOpts = {
                  file_types = ["markdown"];
                };
              };
            };
          };
          typescript = {
            enable = true;
            lsp.enable = true;
            format.type = ["prettier"];
            extensions.ts-error-translator.enable = true;
          };
          html.enable = false;
          lua.enable = true;
          css.enable = true;
          typst = {
            enable = true;
            extensions = {
              typst-concealer.enable = true;
              typst-preview-nvim.enable = true;
            };
          };
          rust = {
            enable = true;
            extensions = {
              crates-nvim.enable = true;
            };
          };
        };
      };
    };
  };
}
