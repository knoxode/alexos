let
  map = mode: key: action: desc: {
    inherit key action desc;
    mode = [mode];
  };
in {
  flake.modules.nixos.common.programs.nvf.settings.vim = {
    binds = {
      whichKey.enable = true;
      cheatsheet.enable = true;
    };
    # cheatsheet.nvim lists every cheatsheet.txt on the runtimepath, so this
    # folder adds our own sheet (completion, snippets, LSP) to the stock one.
    additionalRuntimePaths = [../cheatsheet];

    maps.normal."<leader>e" = {
      action = "<CMD>Neotree toggle<CR>";
      silent = false;
    };

    # <leader>ff (find files) and <leader>fg (live grep) come from nvf's
    # telescope defaults. Do not reuse <leader>l*: nvf reserves it for LSP
    # (<leader>lgd, <leader>lgr, ...).
    keymaps = [
      (map "n" "<leader>?" "<cmd>Cheatsheet<CR>" "Cheatsheet")
      (map "n" "<leader>nh" ":nohl<CR>" "Clear search highlights")
      (map "n" "<leader>nb" ":Navbuddy<CR>" "Open Navbuddy")
      (map "n" "<leader>fe" "<cmd>Neotree toggle<cr>" "File browser toggle")

      (map "i" "jk" "<ESC>" "Exit insert mode")
      (map "i" "<C-h>" "<Left>" "Move left in insert mode")
      (map "i" "<C-j>" "<Down>" "Move down in insert mode")
      (map "i" "<C-k>" "<Up>" "Move up in insert mode")
      (map "i" "<C-l>" "<Right>" "Move right in insert mode")

      (map "n" "<leader>dj" "<cmd>NixDiagNext<CR>" "Go to next diagnostic")
      (map "n" "<leader>dk" "<cmd>NixDiagPrev<CR>" "Go to previous diagnostic")
      (map "n" "<leader>dl" "<cmd>NixDiagFloat<CR>" "Show diagnostic details")
      (map "n" "<leader>dt" "<cmd>Trouble diagnostics toggle<cr>" "Toggle diagnostics list")
      # nixd only offers a quickfix when the requested range overlaps the
      # diagnostic; the default <leader>la sends just the cursor position.
      (map "n" "<leader>lA" "<cmd>CodeActionLine<CR>" "Code actions for the whole line")
    ];
  };
}
