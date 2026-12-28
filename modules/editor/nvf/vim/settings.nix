# What the editor has: only what differs from nvf's defaults. Languages, keys and
# notes have files of their own.
{
  flake.modules.nixos.common = {pkgs, ...}: {
    programs.nvf.settings.vim = {
      withNodeJs = true;
      enableLuaLoader = true;
      options = {
        tabstop = 4;
        shiftwidth = 2;
        wrap = false;
      };
      clipboard = {
        enable = true;
        registers = "unnamedplus";
        providers = {
          wl-copy.enable = true;
          xsel.enable = true;
        };
      };

      # Looks
      theme = {
        enable = true;
        name = "catppuccin";
        style = "mocha";
        transparent = true;
      };
      dashboard.alpha.enable = true;
      minimap.minimap-vim.enable = true;
      notify.nvim-notify.enable = true;
      statusline.lualine = {
        enable = true;
        integrations.breadcrumbs.navbuddy.enable = true;
      };
      tabline.nvimBufferline = {
        enable = true;
        # <leader>bn / <leader>bp cycle, <leader>bc picks, <leader>bmn / bmp
        # move. Closing was unbound (mouse-only); bufdelete keeps the layout.
        mappings.closeCurrent = "<leader>bd";
      };
      ui = {
        borders.enable = true;
        noice.enable = true;
        colorizer.enable = true;
        illuminate.enable = true;
        fastaction.enable = true;
        smartcolumn = {
          enable = true;
          setupOpts.custom_colorcolumn = {
            nix = "110";
            ruby = "120";
            java = "130";
            go = ["90" "130"];
          };
        };
      };
      visuals = {
        nvim-scrollbar.enable = true;
        nvim-web-devicons.enable = true;
        nvim-cursorline.enable = true;
        cinnamon-nvim.enable = true;
        fidget-nvim.enable = true;
        highlight-undo.enable = true;
        indent-blankline.enable = true;
      };

      # Finding and moving
      telescope = {
        enable = true;
        # With the other buffer keys; nvf has it at <leader>fb.
        mappings.buffers = "<leader>bf";
      };
      filetree.neo-tree.enable = true;
      projects.project-nvim.enable = true;
      utility = {
        diffview-nvim.enable = true;
        icon-picker.enable = true;
        surround.enable = true;
        multicursors.enable = true;
        smart-splits.enable = true;
        undotree.enable = true;
        images.img-clip.enable = true;
        motion = {
          # Not hop: its <leader>h collides with gitsigns' <leader>h* keys.
          leap.enable = true;
          precognition.enable = true;
        };
      };

      # Editing
      autopairs.nvim-autopairs.enable = true;
      comments.comment-nvim.enable = true;
      autocomplete.blink-cmp = {
        enable = true;
        friendly-snippets.enable = true;
        setupOpts = {
          # Nothing is preselected, so Enter stays a newline until an entry is
          # chosen with Tab, and the docs pane follows the chosen entry.
          completion.list.selection.preselect = false;
          signature.enabled = true;
          # The command line uses the same keys and selection rules as buffers:
          # nothing preselected, Tab/Shift-Tab choose, Enter accepts a chosen
          # entry and otherwise runs the line as typed.
          cmdline = {
            keymap.preset = "inherit";
            completion.list.selection.preselect = false;
          };
        };
      };
      treesitter = {
        enable = true;
        context.enable = true;
        grammars = with pkgs.vimPlugins.nvim-treesitter.builtGrammars; [r markdown rnoweb yaml toml];
      };
      diagnostics = {
        enable = true;
        config.virtual_lines.enable = true;
      };

      # Tools
      git = {
        enable = true;
        # nvf defaults this to <leader>td, which is a prefix of
        # todo-comments' <leader>td{q,s,t}.
        gitsigns.mappings.toggleDeleted = "<leader>hx";
      };
      terminal.toggleterm = {
        enable = true;
        lazygit.enable = true;
        setupOpts = {
          direction = "float";
          winbar.enabled = true;
          float_opts = {
            border = "rounded";
            #winblend = 1;
          };
        };
      };

      # Lua lives in modules/editor/nvf/lua; see its README.
      extraLuaFiles = [../lua/floating-help.lua];
    };
  };
}
