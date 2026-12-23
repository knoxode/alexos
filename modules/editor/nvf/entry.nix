{inputs, ...}: {
  # The owner's Neovim as `nix run .#neovim`. nvf is a wrapper of its own, but its
  # settings are part of a host.
  perSystem.packages.neovim = let
    inherit (inputs.self.nixosConfigurations.reuby.config) alexos;
  in
    alexos.users.${alexos.owner}.neovim.vim.build.finalPackage;

  flake.modules.nixos.common = {
    lib,
    options,
    pkgs,
    ...
  }: let
    inherit (options.programs.nvf) settings;
  in {
    imports = [inputs.nvf.nixosModules.default];

    # The editor each account gets: programs.nvf.settings, which every feature here
    # adds to, plus what is set for that account alone.
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({config, ...}: {
        options.neovim = lib.mkOption {
          inherit (settings) type;
          default = {};
          description = "nvf settings for this account, on top of programs.nvf.settings.";
        };
        config = {
          neovim = lib.mkMerge settings.definitions;
          packages = [config.neovim.vim.build.finalPackage];
        };
      }));
    };

    config = {
      # `enable` stays off: it would also install the shared settings system-wide.
      programs.nvf = {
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

      # NixOS defaults EDITOR to nano; sops and others open this instead.
      environment.variables = {
        EDITOR = "nvim";
        VISUAL = "nvim";
      };

      # Builds the spell list of programming words that vim-dirtytalk ships, when it
      # is missing or Neovim changed. Runs at a switch and at login.
      system.userActivationScripts.dirtytalk = ''
        nvim="/etc/profiles/per-user/$(id -un)/bin/nvim"
        data="''${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/spell"
        if [ -x "$nvim" ] && {
          [ ! -e "$data/programming.utf-8.spl" ] ||
            [ "$(readlink -f "$nvim")" != "$(cat "$data/.dirtytalk-built-by" 2>/dev/null)" ]
        }; then
          mkdir -p "$data"
          if "$nvim" --headless -c DirtytalkUpdate -c 'qa!' 2>/dev/null; then
            readlink -f "$nvim" > "$data/.dirtytalk-built-by"
          else
            echo "DirtytalkUpdate failed: run it in Neovim"
          fi
        fi
      '';
    };
  };
}
