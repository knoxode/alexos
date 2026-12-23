{
  flake.modules.homeManager."nvf" = {
    host,
    osConfig,
    ...
  }: let
    repoRoot = osConfig.alexos.repoRoot;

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

      options = {
        # NixOS and hjem options, including everything under alexos.*.
        nixos.expr = "${flake}.nixosConfigurations.${host}.options";

        # Home Manager options as the integrated module sees them. The bare
        # `users.type.getSubOptions []` only covers sharedModules; modules a
        # user imports (`home-manager.users.<name>.imports`, e.g. an input's
        # homeManagerModules) would be missing. So the user submodule type is
        # extended with every definition made to home-manager.users, from any
        # NixOS module, and whatever those import follows without a list to
        # maintain. nvf's setupOpts need no extra expression: the patched nixd
        # unwraps them (packages/nixd).
        home-manager.expr = ''
          let
            f = ${flake};
            lib = f.inputs.nixpkgs.lib;
            users = f.nixosConfigurations.${host}.options.home-manager.users;
            payload = users.type.nestedTypes.elemType.functor.payload;
            plain = d: !(d.value ? _type);
            userModules = lib.concatMap (d:
              map (m: {
                _file = d.file;
                imports = [m];
              }) (lib.attrValues d.value)) (lib.filter plain users.definitionsWithLocations);
          in
            (lib.types.submoduleWith (payload // {
              modules = payload.modules ++ userModules;
            })).getSubOptions []
        '';
      };
    };
  };
}
