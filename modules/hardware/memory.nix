# Memory policy: zswap in front of disk swap, tmpfs /tmp, tuned VM sysctls.
#
# - zswap, not zram: zswap suits systems with disk swap and hibernation,
#   handles incompressible data better and tiers automatically. zram
#   conflicts with it and cannot hibernate, so it is off.
# - zswap pool: zstd (best ratio for Nix builds), capped at 25% of RAM, with
#   the shrinker reclaiming under pressure.
# - /tmp is tmpfs: faster IO for builds, no SSD wear. Large spill goes to the
#   zswap-backed swap, not straight to disk.
# - transparent_hugepage=always: helps games and large allocations.
# - Sysctls for zswap on SSD:
#   - swappiness 100: prefer swap over dropping cache on fast storage
#   - page-cluster 0: no readahead, compressed swap has no locality
#   - watermark_scale_factor 125: earlier reclaim
#   - vfs_cache_pressure 50: keep the dentry and inode cache
{
  flake.modules.nixos."memory" = {...}: {
    boot.zswap = {
      enable = true;
      compressor = "zstd";
      maxPoolPercent = 25;
      shrinkerEnabled = true;
    };

    zramSwap.enable = false;

    boot.tmp.useTmpfs = true;

    boot.kernelParams = [
      "transparent_hugepage=always"
    ];

    boot.kernel.sysctl = {
      "vm.swappiness" = 100;
      "vm.page-cluster" = 0;
      "vm.watermark_boost_factor" = 0;
      "vm.watermark_scale_factor" = 125;
      "vm.vfs_cache_pressure" = 50;
      "vm.stat_interval" = 10;
    };
  };
}
