{
  flake.modules.homeManager."nvf" = {...}: {
    programs.nvf.settings.vim = {
      lsp.servers.harper.settings = {
        diagnosticSeverity = "hint";
        dialect = "British";
        linters = {
          OrthographicConsistency = false;
        };
      };

      extraLuaFiles = [../lua/harper-diagnostics.lua];

      keymaps = [
        {
          key = "<leader>dh";
          mode = ["n"];
          action = "<cmd>HarperVirtualLines<CR>";
          desc = "Toggle Harper virtual lines";
        }
      ];
    };
  };
}
