# Hardware policy shared by every host. Hosts only add facts (device UUIDs,
# CPU, resume offset) in hosts/<host>/hardware.nix.
#
# - boot.nix: bootloader, ESP mount, menu timeout
# - eac.nix: eac-gaming specialisation (signed CachyOS EAC kernel)
# - kernel.nix: default kernel and initrd compression
# - memory.nix: zswap, tmpfs /tmp, VM sysctls
# - platform.nix: hardware scan defaults, DHCP
# - secure-boot.nix: alexos-secure-boot tool and kernel-signing hook
{...}: {
  imports = [
    ./boot.nix
    ./eac.nix
    ./kernel.nix
    ./memory.nix
    ./platform.nix
    ./secure-boot.nix
  ];
}
