{
  flake.modules.homeManager."nvf" = {...}: {
    programs.nvf = {
      settings.vim = {
        binds = {
          whichKey.enable = true;
          cheatsheet.enable = true;
        };

        # cheatsheet.nvim lists every cheatsheet.txt on the runtimepath, so this
        # folder adds our own sheet (completion, snippets, LSP) to the stock one.
        additionalRuntimePaths = [../cheatsheet];

        keymaps = [
          {
            key = "<leader>?";
            mode = ["n"];
            action = "<cmd>Cheatsheet<CR>";
            desc = "Cheatsheet";
          }
        ];
      };
    };
  };
}
