{
  flake.modules.nixos."host-reuby" = {lib, ...}: {
    boot = {
      initrd = {
        availableKernelModules = [
          "xhci_pci"
          "thunderbolt"
          "nvme"
          "usb_storage"
          "sd_mod"
          "rtsx_pci_sdmmc"
        ];
        kernelModules = ["dm-snapshot"];
        luks.devices.luks-root = {
          device = "/dev/disk/by-uuid/18259c3e-e044-4752-86ea-b5f79fd1463c";
        };
      };
      kernelParams = [
        "i915.force_probe=!7d45"
        "xe.force_probe=7d45"
      ];

      kernelModules = [
        "kvm-intel"
        "i2c-dev"
      ];
    };

    fileSystems."/" = {
      device = "/dev/vg/root";
      fsType = "ext4";
    };

    # The ESP is 512 MiB, half the other hosts.

    fileSystems."/boot" = {
      device = "/dev/disk/by-uuid/1A2E-3DAB";
      # Previous mask; drop with the grub setting when reuby is migrated.
      options = lib.mkForce ["fmask=0022" "dmask=0022"];
    };

    swapDevices = [{device = "/dev/vg/swap";}];

    hardware.cpu.intel.updateMicrocode = true;
  };
}
