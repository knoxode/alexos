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
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    import-tree.url = "github:denful/import-tree";
    # Programs with their config built in; see docs/architecture/wrappers.md.
    nix-wrapper-modules = {
      url = "github:nix-community/nix-wrapper-modules";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    # Private. CI uses .github/nixstead in its place: see docs/operations/ci.md.
    # `production` is what the homelab runs, so the command matches it.
    nixstead = {
      url = "github:knoxode/nixstead/production";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        import-tree.follows = "import-tree";
      };
    };
    # PINNED: neovim only. nixpkgs's neovim 0.13 runs a new `autoread` plugin
    # that needs a writable $HOME, which breaks nvf's spellfile build in the
    # Nix sandbox (nvf-compile-spellfiles exits 1). The rev below is the
    # last nixpkgs lock whose neovim is 0.12. Revert when nvf or nixpkgs fix
    # that build; then delete this input and `vim.package` in
    # modules/editor/nvf/entry.nix.
    nixpkgs-neovim.url = "github:NixOS/nixpkgs/f13cc2263db2091fb4650f8029eb334455cbde33";
    # PINNED: devenv only. nixos-unstable builds the Nix inside devenv with a libgit2
    # it can't use. The rev below is the last nixpkgs lock whose devenv builds.
    # Delete this input and take devenv from pkgs again, in modules/base/packages.nix,
    # once nixos-unstable has nixpkgs#607650.
    nixpkgs-devenv.url = "github:NixOS/nixpkgs/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6";
    # Dashlane CLI release (not in nixpkgs); bump with scripts/bump-dcli.sh.
    # Held at 6.2642.0: 6.2649.1 crashes at startup.
    dcli-bin = {
      url = "file+https://github.com/Dashlane/dashlane-cli/releases/download/v6.2652.0/dcli-linux-x64";
      flake = false;
    };
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake {inherit inputs;} (inputs.import-tree ./modules);
}
