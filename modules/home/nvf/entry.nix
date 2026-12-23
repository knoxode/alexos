{
  flake.modules.homeManager."nvf" = {
    config,
    inputs,
    pkgs,
    ...
  }: {
    programs.nvf = {
      enable = true;
      settings.vim = {
        # Pinned to neovim 0.12; see nixpkgs-neovim in flake.nix.
        package = inputs.nixpkgs-neovim.legacyPackages.${pkgs.stdenv.hostPlatform.system}.neovim-unwrapped;
        vimAlias = true;
        viAlias = true;
        withNodeJs = true;
        lineNumberMode = "relNumber";
        enableLuaLoader = true;
        preventJunkFiles = true;
        options = {
          tabstop = 4;
          shiftwidth = 2;
          wrap = false;
        };

        session = {
          nvim-session-manager.enable = false;
        };
        comments = {
          comment-nvim.enable = true;
        };
      };
    };

    home.activation = {
      dirtytalkUpdate = ''
        # Create the spell directory if it doesn't exist
        mkdir -p "$HOME/.local/share/nvim/site/spell"

        # Try to run DirtytalkUpdate in headless mode with better error handling
        if ! ${config.programs.nvf.finalPackage}/bin/nvim --headless -c "DirtytalkUpdate" -c "qa!" 2>/dev/null; then
          echo "Note: DirtytalkUpdate will run automatically on first Neovim startup"
        fi
      '';
    };
  };
}
