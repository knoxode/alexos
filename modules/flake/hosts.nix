{
  inputs,
  lib,
  ...
}: let
  hosts = ["reuby" "node" "nomad"];

  # Home Manager features are still every module not named user-*; those are
  # per-account and get picked by name.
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
          inherit inputs host;
          flakeRoot = ../../.;
        };
        modules = [
          modules.nixos.common
          modules.nixos."host-${host}"
          {home-manager.sharedModules = features ["user-"] modules.homeManager;}
        ];
      }
  );
}
