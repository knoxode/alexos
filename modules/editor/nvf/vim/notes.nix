{
  flake.modules.nixos.common = {lib, ...}: let
    map = key: action: desc: {
      inherit key action desc;
      mode = ["n"];
    };
  in {
    config.programs.nvf.settings.vim.notes.todo-comments.enable = true;

    # Only for the accounts with a vault (alexos.users.<name>.obsidian.enable).
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({
        name,
        config,
        ...
      }: {
        options.obsidian.enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Enable the Obsidian nvf integration and keymaps.";
        };

        config.neovim.vim = lib.mkIf config.obsidian.enable {
          notes.obsidian = {
            enable = true;
            setupOpts = {
              legacy_commands = false;
              ui.enable = false;
              picker.name = "telescope.nvim";

              # New notes are created in the directory of the note being edited,
              # so creating one while in DPhil/Seminars/ keeps it there.
              # (`notes_subdir` would flatten everything into one directory; it
              # is only consulted when this is "notes_subdir".)
              new_notes_location = "current_dir";
              # Readable title-based filenames instead of the default zettel IDs
              # (e.g. 1770032067-USPT.md). This is a reference to an
              # obsidian.nvim function, not inline logic: setupOpts only accepts
              # a Lua value here, so it cannot live in modules/editor/nvf/lua.
              note_id_func = lib.generators.mkLuaInline ''require("obsidian.builtin").title_id'';

              daily_notes = {
                folder = "Daily Notes";
                date_format = "%Y-%m-%d";
              };
              templates.folder = "Templates";
              attachments.folder = "attachments";

              # Completion comes from obsidian.nvim's built-in obsidian-ls LSP
              # server since v3; `completion.blink` was removed upstream.
              workspaces = [
                {
                  name = "second_brain";
                  path = "/home/${name}/Documents/syncthing/obsidian/second_brain/";
                }
              ];
            };
          };

          extraLuaFiles = [../lua/obsidian.lua];

          keymaps = [
            (map "<leader>oo" "<cmd>Obsidian open<cr>" "Open Obsidian note under cursor")
            (map "<leader>off" "<cmd>Obsidian quick_switch<cr>" "Obsidian - Fuzzy Find Files")
            (map "<leader>ofg" "<cmd>Obsidian search<cr>" "Search Obsidian vault using fuzzy finder")
            (map "<leader>on" "<cmd>ObsidianNewInFolder<cr>" "New Obsidian note in a chosen folder")
            (map "<leader>oc" "<cmd>Obsidian new<cr>" "New Obsidian note in the current directory")
            (map "<leader>ob" "<cmd>ObsidianBacklinks<cr>" " Obsidian: Show backlinks")
            (map "<leader>ot" "<cmd>ObsidianToday<cr>" " Obsidian: Open today's note")
            (map "<leader>opi" "<cmd>ObsidianPasteImg<cr>" " Obsidian: Paste Image from Clipboard (saved into vault)")
          ];
        };
      }));
    };
  };
}
