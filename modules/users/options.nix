{
  flake.modules.nixos."users" = {
    config,
    lib,
    ...
  }: let
    cfg = config.alexos;
    owners = lib.attrNames (lib.filterAttrs (_: u: u.owner) cfg.users);
  in {
    options.alexos = {
      users = lib.mkOption {
        type = lib.types.attrsOf (lib.types.submodule {
          options = {
            owner = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = ''
                The account that owns the machine and its checkout: it gets wheel,
                the repository checkout in its home, the sops secret ownership and
                the Hyprland development tools. Exactly one user must be the owner.
              '';
            };
            description = lib.mkOption {
              type = lib.types.str;
              description = "Full name shown in login screens.";
            };
            hashedPassword = lib.mkOption {
              type = lib.types.str;
              description = "Password hash (users.mutableUsers is false).";
            };
            authorizedKeys = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [];
              description = "SSH public keys accepted for this account.";
            };
            extraGroups = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [];
              description = "Groups on top of the ones every account gets.";
            };
            linger = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Keep the user's systemd instance running without a login.";
            };
            profilePicture = lib.mkOption {
              type = lib.types.enum ["jpg" "png"];
              default = "png";
              description = "File extension for the profile picture in the asset bucket.";
            };
            wallpaper = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "Wallpaper filename under ~/Pictures/DesktopBackground.";
            };
            assets = lib.mkOption {
              type = lib.types.submodule {
                options = {
                  wallpapers = lib.mkOption {
                    type = lib.types.str;
                    default = "";
                  };
                  profile = lib.mkOption {
                    type = lib.types.str;
                    default = "";
                  };
                };
              };
              default = {};
              description = "SHA-256 hashes for the fetched desktop assets.";
            };
            obsidian.enable = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Enable the Obsidian nvf integration and keymaps.";
            };
          };
        });
        default = {};
        description = ''
          Accounts on this host. Each is defined in modules/users/<name>/ as
          flake.modules.nixos."user-<name>", and hosts pick the accounts they carry.
          Modules add options of their own here for what an account can have to
          itself, such as neovim, firefox, packages and files.
        '';
      };

      owner = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        description = "Name of the one user with owner = true.";
      };

      repoRoot = lib.mkOption {
        type = lib.types.str;
        default = "/home/${cfg.owner}/alexos";
        description = "Where the alexos checkout lives: in the owner's home.";
      };
    };

    config = {
      alexos.owner =
        if owners == []
        then ""
        else lib.head owners;
      assertions = [
        {
          assertion = lib.length owners == 1;
          message = "exactly one alexos.users.<name>.owner must be true (found: ${toString owners}).";
        }
      ];
    };
  };
}
