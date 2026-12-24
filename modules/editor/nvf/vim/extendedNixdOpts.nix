{
  flake.modules.nixos.common = {
    host,
    config,
    lib,
    pkgs,
    ...
  }: let
    repoRoot = config.alexos.repoRoot;

    # The flake nixd reads options from. nixd evaluates these expressions with
    # the editor's working directory as `./.`, so walking up from there finds
    # the checkout being edited (a worktree included) and options added on a
    # branch complete straight away. Outside any flake, fall back to the
    # owner's checkout.
    flake = ''
      (let
        up = d:
          if builtins.pathExists (d + "/flake.nix")
          then d
          else if toString d == "/"
          then null
          else up (dirOf d);
        found = up ./.;
      in
        builtins.getFlake (
          if found == null
          then "${repoRoot}"
          else toString found
        ))
    '';

    # nixd completes nothing inside options such as nvf's `setupOpts`, which are "null
    # or a submodule". Only Neovim gets the patched one, so anything else that contains
    # nixd still comes from the NixOS cache. Remove once this is fixed:
    # https://github.com/nix-community/nixd/issues/738
    nixd = pkgs.nixd.override {
      nixt = pkgs.nixt.overrideAttrs {
        src = pkgs.applyPatches {
          name = "source";
          inherit (pkgs.nixd) src;
          patches = [./0001-libnixt-unwrap-wrapper-submodule-options.patch];
        };
      };
    };
  in {
    programs.nvf.settings.vim.lsp.servers.nixd = {
      cmd = lib.mkForce [(lib.getExe nixd)];
      settings.nixd = {
        nixpkgs.expr = "import ${flake}.inputs.nixpkgs { system = builtins.currentSystem; }";

        # Everything on a host is a NixOS option, including alexos.*.
        options = {
          nixos.expr = "${flake}.nixosConfigurations.${host}.options";
          # The options of the wrapped programs, at flake.wrappers.<program>.
          wrappers.expr = "{ flake.wrappers = builtins.mapAttrs (_: w: w.extendModules.options) ${flake}.wrappers; }";
        };
      };
    };
  };
}
