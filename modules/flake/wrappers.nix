# Programs with their config built in. `flake.wrappers.<program>`, set in the
# program's own file, becomes
# - a package: `nix run .#<program>`, on any machine with Nix
# - alexos.users.<name>.wrappers.<program>: `enable`, and every option of the
#   wrapper to change it for that account
# - wrappers.<program> in the NixOS modules that import its `install`, for a
#   program every account shares
# See docs/architecture/wrappers.md.
{
  config,
  inputs,
  lib,
  ...
}: let
  inherit (config.flake) wrappers;
in {
  imports = [inputs.nix-wrapper-modules.flakeModules.wrappers];

  perSystem = {system, ...}: {
    # As on the hosts, so both use the same builds.
    wrappers.pkgs = import inputs.nixpkgs {
      inherit system;
      config.allowUnfree = true;
    };
  };

  flake.modules.nixos.common = {pkgs, ...}: {
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        # The wrappers' install module for hjem, whose accounts also have a
        # `packages` list.
        imports =
          lib.mapAttrsToList (_: wrapper: args:
            wrapper.install (args
              // {
                _class = "hjem";
                specialArgs = {inherit pkgs;};
              }))
          wrappers;
      });
    };
  };
}
