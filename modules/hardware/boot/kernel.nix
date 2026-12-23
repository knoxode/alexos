# Kernel policy shared by every host.
#
# - CachyOS BORE LTO kernel everywhere: one scheduler choice fleet-wide.
# - mkDefault, so the eac-gaming specialisation can swap in the signed kernel.
# - lz4 initrd compression: decompresses about twice as fast as zstd. The
#   archive grows about 30% but only lives briefly in RAM.
{
  flake.modules.nixos."kernel" = {
    lib,
    pkgs,
    ...
  }: {
    boot.kernelPackages =
      lib.mkDefault
      pkgs.cachyosKernels.linuxPackages-cachyos-bore-lto-x86_64-v3;

    boot.initrd.compressor = "lz4";
  };
}
