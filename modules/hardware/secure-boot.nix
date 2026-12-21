# Secure Boot tooling for hosts that boot the signed EAC kernel.
#
# - alexos-secure-boot is on PATH (see modules/packages/secure-boot.nix).
# - After every bootloader install it signs the copied BORE kernels. It does
#   nothing until `alexos-secure-boot enroll` has created the host's own keys.
{
  config,
  lib,
  pkgs,
  ...
}: let
  secureBoot = pkgs.callPackage ../packages/secure-boot.nix {
    cachyosCa = "${pkgs.cachyosKernels.cachyos-eac-signing-key}/cachyos-eac-ca.der";
  };
in {
  config = lib.mkIf config.alexos.host.eacGaming {
    environment.systemPackages = [secureBoot];
    boot.loader.systemd-boot.extraInstallCommands = "${lib.getExe secureBoot} sign";
  };
}
