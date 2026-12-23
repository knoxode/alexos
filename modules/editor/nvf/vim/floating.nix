{
  flake.modules.homeManager."nvf" = {...}: {
    programs.nvf.settings.vim = {
      # Lua lives in modules/editor/nvf/lua; see its README.
      extraLuaFiles = [../lua/floating-help.lua];
    };
  };
}
