{
  inputs,
  lib,
  ...
}: let
  username = "shaiikura";
  hosts = ["reuby" "node" "nomad"];

  # Features are every module not named host-* or user-*; those are per-machine
  # and per-account and get picked by name.
  features = prefixes: modules:
    lib.attrValues (lib.filterAttrs (name: _: !lib.any (p: lib.hasPrefix p name) prefixes) modules);
in {
  flake.nixosConfigurations = lib.genAttrs hosts (
    host: let
      modules = inputs.self.modules;
    in
      inputs.nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = {
          inherit inputs username host;
          repoRoot = "/home/${username}/alexos";
          flakeRoot = ../../.;
        };
        modules =
          features ["host-" "user-"] modules.nixos
          ++ [
            modules.nixos."host-${host}"
            {home-manager.sharedModules = features ["user-"] modules.homeManager;}
          ];
      }
  );
}
