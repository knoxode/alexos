{
  flake.modules.nixos.common = {
    host,
    config,
    lib,
    pkgs,
    ...
  }: let
    # nixd starts these expressions in the folder of the flake being edited (a
    # worktree included), so options added on a branch complete straight away.
    # Outside any flake, they use the owner's checkout.
    withFlake = expr: ''
      let
        up = d:
          if builtins.pathExists (d + "/flake.nix")
          then toString d
          else if toString d == "/"
          then "${config.alexos.repoRoot}"
          else up (dirOf d);
        flake = builtins.getFlake (up ./.);
        own = builtins.getFlake "${config.alexos.repoRoot}";
      in
        ${expr}
    '';

    # Only Neovim gets the patched nixd, so anything else that contains it still comes
    # from the NixOS cache. Each patch says what it is for; drop those that nixd has.
    nixd = let
      patched = package:
        package.overrideAttrs {
          src = pkgs.applyPatches {
            name = "source";
            inherit (pkgs.nixd) src;
            patches = lib.filesystem.listFilesRecursive ./nixd-patches;
          };
        };
    in
      patched (pkgs.nixd.override {
        nixf = patched pkgs.nixf;
        nixt = patched pkgs.nixt;
      });
  in {
    programs.nvf.settings.vim = {
      lsp.servers.nixd = {
        cmd = lib.mkForce [(lib.getExe nixd)];
        settings.nixd = {
          nixpkgs.expr = withFlake "import (flake.inputs.nixpkgs or own.inputs.nixpkgs) { system = builtins.currentSystem; }";

          options = {
            # Everything on a host is a NixOS option, including alexos.*. A flake without
            # this host has its first one used, and a flake without hosts this one.
            nixos.expr = withFlake ''
              let hosts = flake.nixosConfigurations or {}; in
              (hosts.${host} or (
                if hosts == {}
                then own.nixosConfigurations.${host}
                else builtins.head (builtins.attrValues hosts)
              )).options
            '';

            # What goes around the modules: perSystem, the names of the bundles, the options
            # of the wrapped programs, and options that a flake declares for itself.
            flake.expr = withFlake ''
              let inherit (flake) inputs; in
              (
                if inputs ? flake-parts && inputs ? import-tree && builtins.pathExists "''${flake}/modules"
                then
                  (inputs.flake-parts.lib.evalFlakeModule
                    { inputs = inputs // { self = flake; }; }
                    (inputs.import-tree "''${flake}/modules")).options
                else {}
              )
              // {
                flake = {
                  modules = builtins.mapAttrs (_: builtins.mapAttrs (_: _: {})) (flake.modules or {});
                  wrappers = builtins.mapAttrs (_: w: w.extendModules.options) (flake.wrappers or {});
                };
              }
            '';
          };
        };
      };

      extraLuaFiles = [../lua/nixd-refresh.lua];
    };
  };
}
