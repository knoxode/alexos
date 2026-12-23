# Firefox Nightly, per account: its own policies and profiles. The NixOS module
# (programs.firefox) has one set of policies for everyone and no profiles.
{
  flake.modules.nixos."firefox" = {
    inputs,
    lib,
    options,
    pkgs,
    ...
  }: let
    package = inputs.firefox.packages.${pkgs.stdenv.hostPlatform.system}.firefox-nightly-bin;
    configDir = ".config/mozilla/firefox";
    # Firefox's own id, under which extension packages keep their files.
    appId = "{ec8030f7-c20a-464f-9b0e-13a3a9e97384}";

    profile = {
      options = {
        id = lib.mkOption {
          type = lib.types.ints.unsigned;
          default = 0;
          description = "Number of the profile, counted from 0 without gaps. Profile 0 is the default one.";
        };
        settings = lib.mkOption {
          type = lib.types.attrsOf (lib.types.oneOf [lib.types.bool lib.types.int lib.types.str]);
          default = {};
          description = "about:config preferences (user.js).";
        };
        extensions = lib.mkOption {
          type = lib.types.listOf lib.types.package;
          default = [];
          description = "Extension packages. Firefox asks once before enabling each.";
        };
      };
    };

    userJs = settings:
      pkgs.writeText "user.js" (lib.concatStrings (lib.mapAttrsToList (key: value: ''
          user_pref(${builtins.toJSON key}, ${builtins.toJSON value});
        '')
        settings));
  in {
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({
        config,
        name,
        ...
      }: let
        cfg = config.firefox;
      in {
        options.firefox = {
          enable = lib.mkEnableOption "Firefox Nightly for this account";
          policies = lib.mkOption {
            inherit (options.programs.firefox.policies) type description;
            default = {};
          };
          profiles = lib.mkOption {
            type = lib.types.attrsOf (lib.types.submodule profile);
            default = {};
            description = "Profiles by name, which is also their directory.";
          };
        };

        config = lib.mkIf cfg.enable {
          packages = [
            (package.override (old: {
              # Set, so the wrapper does not look for nixpkgs config.firefox.
              cfg = old.cfg or {};
              extraPolicies = cfg.policies;
              appDataDir = "/home/${name}/${configDir}";
            }))
          ];
          files =
            {
              "${configDir}/profiles.ini" = (pkgs.formats.ini {}).generate "profiles.ini" ({
                  General = {
                    StartWithLastProfile = 1;
                    Version = 2;
                  };
                }
                // lib.mapAttrs' (name: p: {
                  name = "Profile${toString p.id}";
                  value = {
                    Name = name;
                    Path = name;
                    IsRelative = 1;
                    Default =
                      if p.id == 0
                      then 1
                      else 0;
                  };
                })
                cfg.profiles);
            }
            // lib.concatMapAttrs (name: p:
              {"${configDir}/${name}/user.js" = userJs p.settings;}
              # One link each, so the account can still install others.
              // lib.listToAttrs (map (addon: {
                  name = "${configDir}/${name}/extensions/${addon.addonId}.xpi";
                  value = "${addon}/share/mozilla/extensions/${appId}/${addon.addonId}.xpi";
                })
                p.extensions))
            cfg.profiles;
        };
      }));
    };
  };
}
