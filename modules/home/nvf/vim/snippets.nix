{...}: {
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
            # Command line: the first match is highlighted without touching what
            # was typed, and Enter accepts it into the line (a second Enter runs
            # it). Tab/Shift-Tab move through the matches; <C-e> closes the menu.
            cmdline = {
              keymap = {
                preset = "inherit";
                "<CR>" = ["accept" "fallback"];
              };
              completion.list.selection = {
                preselect = true;
                auto_insert = false;
              };
            };
          };

          "friendly-snippets" = {
            enable = true;
          };
        };
      };
    };
  };
}
