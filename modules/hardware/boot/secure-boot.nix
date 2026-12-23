# Secure Boot tooling for hosts that boot the signed EAC kernel (the eac module
# imports this one).
#
# - alexos-secure-boot is on PATH (see packages/secure-boot.nix).
# - After every bootloader install it signs the copied BORE kernels. It does
#   nothing until `alexos-secure-boot enroll` has created the host's own keys.
{
  flake.modules.nixos."secure-boot" = {
    lib,
    pkgs,
    ...
  }: let
    secureBoot = pkgs.callPackage ../../../packages/secure-boot.nix {
      cachyosCa = "${pkgs.cachyosKernels.cachyos-eac-signing-key}/cachyos-eac-ca.der";
    };
  in {
    config = {
      environment.systemPackages = [secureBoot];
      boot.loader.systemd-boot.extraInstallCommands = "${lib.getExe secureBoot} sign";
    };
  };
}
