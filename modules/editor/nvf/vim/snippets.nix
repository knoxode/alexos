{
  flake.modules.homeManager."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        # snippets.luasnip.enable = true;

        autocomplete = {
          "blink-cmp" = {
            enable = true;
            setupOpts = {
              # Nothing is preselected, so Enter stays a newline until an entry is
              # chosen with Tab, and the docs pane follows the chosen entry.
              completion.list.selection.preselect = false;
              signature = {
                enabled = true;
              };
              # The command line uses the same keys and selection rules as buffers:
              # nothing preselected, Tab/Shift-Tab choose, Enter accepts a chosen
              # entry and otherwise runs the line as typed.
              cmdline = {
                keymap.preset = "inherit";
                completion.list.selection.preselect = false;
              };
            };

            "friendly-snippets" = {
              enable = true;
            };
          };
        };
      };
    };
  };
}
