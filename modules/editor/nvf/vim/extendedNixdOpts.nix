{
  flake.modules.nixos.common = {
    host,
    config,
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
  in {
    programs.nvf.settings.vim.lsp.servers.nixd.settings.nixd = {
      nixpkgs.expr = "import ${flake}.inputs.nixpkgs { system = builtins.currentSystem; }";

      # Everything on a host is a NixOS option, including alexos.*. nvf's setupOpts need no
      # expression of their own: the patched nixd unwraps them (packages/nixd).
      options = {
        nixos.expr = "${flake}.nixosConfigurations.${host}.options";
        # The options of the wrapped programs, at flake.wrappers.<program>.
        wrappers.expr = "{ flake.wrappers = builtins.mapAttrs (_: w: w.extendModules.options) ${flake}.wrappers; }";
      };
    };
  };
}
