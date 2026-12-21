{...}: {
  programs.nvf = {
    settings.vim = {
      # snippets.luasnip.enable = true;

      autocomplete = {
        "blink-cmp" = {
          enable = true;
          setupOpts = {
            # The menu opens when typing, or with <C-Space>; never on entering
            # insert mode, where it grabbed Enter/Tab/arrows.
            completion.trigger.show_on_insert = false;
            signature = {
              enabled = true;
            };
            cmdline = {
              keymap = {
                preset = "super-tab"; # allowed values: "none","super-tab","enter",...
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
