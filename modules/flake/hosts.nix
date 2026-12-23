{
  inputs,
  lib,
  ...
}: let
  hosts = ["reuby" "node" "nomad"];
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
        ];
      }
  );
}
