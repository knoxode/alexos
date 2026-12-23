{
  inputs,
  lib,
  ...
}: let
  # Every feature file names its bundle: `common` is on every host, and a host
  # imports `desktop`, `gaming` and any single feature it wants. See AGENTS.md.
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
          # Until the aliases move into `common` themselves.
          (modules.nixos.shell-aliases or {})
          modules.nixos."host-${host}"
        ];
      }
  );
}
