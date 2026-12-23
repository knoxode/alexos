Hardware policy shared by every host. Hosts only add facts (device UUIDs,
CPU, resume offset) in modules/hosts/<host>/hardware.nix.

- boot/boot.nix: bootloader, ESP mount, menu timeout
- boot/eac.nix: eac-gaming specialisation (signed CachyOS EAC kernel)
- boot/kernel.nix: default kernel and initrd compression
- boot/memory.nix: zswap, tmpfs /tmp, VM sysctls
- boot/platform.nix: hardware scan defaults, DHCP
- boot/secure-boot.nix: alexos-secure-boot tool and kernel-signing hook
- devices/: audio, bluetooth, printing, RGB, i2c, power and fan control
- gpu/: one module per GPU stack (gpu-intel, gpu-nvidia, gpu-nvidia-prime, gpu-amd) and
  vm-guest, which hosts import by name, plus gpu-symlink (stable /dev/dri names from
  alexos.gpu.devices) and nvidia-container-toolkit
