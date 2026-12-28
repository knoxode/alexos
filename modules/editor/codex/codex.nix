{
  flake.wrappers.codex = {
    pkgs,
    wlib,
    ...
  }: {
    imports = [wlib.modules.default];
    package = pkgs.codex;
    runtimePkgs = [pkgs.bubblewrap];
  };

  # Codex downloads a prebuilt app-server-daemon binary into ~/.codex/packages/
  # at runtime, which needs the standard FHS dynamic linker to run on NixOS.
  flake.modules.nixos.common = {
    programs.nix-ld.enable = true;
  };
}
