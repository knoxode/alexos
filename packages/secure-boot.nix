# alexos-secure-boot: Secure Boot key enrolment and kernel signing, the same on every host.
#
# - check: read-only report of firmware mode, keys, loader and ESP space.
# - backup: export PK, KEK, db and dbx before anything changes.
# - enroll: needs Setup Mode and --yes. Creates own keys, enrols them with the
#   Microsoft, firmware-vendor and CachyOS CA keys, then signs the kernels.
# - sign: signs unsigned kernels on the ESP. Runs after every bootloader install.
# - verify: shows who signed everything on the ESP.
# - CachyOS's loader and EAC kernel are never re-signed (their doc forbids it).
{
  writeShellApplication,
  coreutils,
  efitools,
  findutils,
  gnugrep,
  openssl,
  sbctl,
  sbsigntool,
  util-linux,
  cachyosCa,
}:
writeShellApplication {
  name = "alexos-secure-boot";
  runtimeInputs = [
    coreutils
    efitools
    findutils
    gnugrep
    openssl
    sbctl
    sbsigntool
    util-linux
  ];
  runtimeEnv.CACHYOS_CA = cachyosCa;
  text = builtins.readFile ./secure-boot.sh;
  meta.description = "Secure Boot key enrolment and kernel signing";
}
