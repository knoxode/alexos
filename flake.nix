{
  description = "Alex's NixOS flake";

  inputs = {
    # Follow nixos-unstable branch HEAD directly. Daily lock PR + build gate
    # catch broken revs; failure analysis posts actionable PR comment with
    # overlay snippet. See docs/operations/ci.md "nixpkgs Channel Strategy".
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    firefox = {
      url = "github:nix-community/flake-firefox-nightly";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Keep its own nixpkgs: overlays.pinned serves packages built from the
    # input's own unstable-small tree, not ours.
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/release";
    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    stylix = {
      url = "github:danth/stylix/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nvf = {
      url = "github:notashelf/nvf";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hermes-agent.url = "github:NousResearch/hermes-agent";
    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Manages ~/.config/hypr only (Home Manager no longer touches Hyprland).
    # hjem-impure swaps the store links for links into the repo on demand.
    hjem = {
      url = "github:feel-co/hjem";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hjem-impure = {
      url = "github:Rexcrazy804/hjem-impure";
      # Only needed by its own tests.
      inputs.nixpkgs.follows = "";
      inputs.hjem.follows = "";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Keep its own nixpkgs: the package needs a working fastmcp, and the
    # current alexos nixpkgs marks fastmcp-slim broken.
    nix-agent.url = "github:JEFF7712/nix-agent";
    import-tree.url = "github:denful/import-tree";
    # Private. CI uses .github/nixstead in its place: see docs/operations/ci.md.
    # Drop the branch once nixstead's main has the command.
    nixstead = {
      url = "github:knoxode/nixstead/unstable-and-vm";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        import-tree.follows = "import-tree";
        # Only its hosts need these.
        comin.follows = "";
        disko.follows = "";
        nixpkgs-bcachefs.follows = "";
      };
    };
    # PINNED: neovim only. nixpkgs's neovim 0.13 runs a new `autoread` plugin
    # that needs a writable $HOME, which breaks nvf's spellfile build in the
    # Nix sandbox (nvf-compile-spellfiles exits 1). The rev below is the
    # last nixpkgs lock whose neovim is 0.12. Revert when nvf or nixpkgs fix
    # that build; then delete this input and `vim.package` in
    # modules/home/nvf/entry.nix.
    nixpkgs-neovim.url = "github:NixOS/nixpkgs/f13cc2263db2091fb4650f8029eb334455cbde33";
    # Dashlane CLI release (not in nixpkgs); bump with scripts/bump-dcli.sh.
    # Held at 6.2642.0: 6.2649.1 crashes at startup.
    dcli-bin = {
      url = "file+https://github.com/Dashlane/dashlane-cli/releases/download/v6.2652.0/dcli-linux-x64";
      flake = false;
    };
  };

  outputs = {nixpkgs, ...} @ inputs: let
    system = "x86_64-linux";
    username = "shaiikura";
    repoRoot = "/home/${username}/alexos";
    flakeRoot = ./.;

    hosts = ["reuby" "node" "nomad"];

    mkHost = host:
      nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = {
          inherit inputs username repoRoot flakeRoot host;
        };
        modules = [./profiles];
      };
    pkgs = nixpkgs.legacyPackages.${system};

    # Shared by the hosts and the checks.
    dashlane-cli = pkgs.callPackage ./modules/packages/dashlane-cli.nix {
      src = inputs.dcli-bin;
      lockFile = ./flake.lock;
    };
  in {
    nixosConfigurations = nixpkgs.lib.genAttrs hosts mkHost;

    packages.${system} = {
      inherit dashlane-cli;
      secure-boot-rehearsal = import ./modules/packages/secure-boot-rehearsal.nix {
        inherit nixpkgs inputs system;
      };
    };

    checks.${system} = import ./modules/packages/checks.nix {
      inherit pkgs nixpkgs system dashlane-cli;
    };

    formatter.x86_64-linux = nixpkgs.legacyPackages.x86_64-linux.alejandra;
  };
}
