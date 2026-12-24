{inputs, ...}: {
  perSystem = {system, ...}: let
    inherit (inputs) nixpkgs;
    pkgs = nixpkgs.legacyPackages.${system};

    # Shared by the hosts and the checks.
    dashlane-cli = pkgs.callPackage ../../packages/dashlane-cli.nix {
      src = inputs.dcli-bin;
      lockFile = ../../flake.lock;
    };
  in {
    packages = {
      inherit dashlane-cli;
      secure-boot-rehearsal = import ../../packages/secure-boot-rehearsal.nix {
        inherit nixpkgs inputs system;
      };
    };

    checks = import ../../packages/checks.nix {
      inherit pkgs nixpkgs system dashlane-cli;
    };

    formatter = pkgs.alejandra;
  };
}
