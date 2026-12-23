{
  flake.modules.nixos."host-node" = {config, ...}: {
    boot = {
      extraModprobeConfig = ''
        options it87 force_id=0x8622
      '';
      initrd = {
        availableKernelModules = ["nvme" "xhci_pci" "ahci" "usbhid" "usb_storage" "sd_mod"];
        kernelModules = ["kvm-amd" "dm-snapshot"];
      };
      # Hibernation: resume from the /var/lib/swapfile (see swapDevices below).
      # resumeDevice is the partition holding it; resume_offset is its first
      # 4K block. If the swapfile is ever deleted+recreated, recompute with:
      #   sudo filefrag -v /var/lib/swapfile | sed -n '4p'
      resumeDevice = "/dev/disk/by-uuid/7d53fa8e-e0ca-46b0-982b-6e75f2b5e35b";
      kernelParams = [
        "acpi_enforce_resources=lax"
        "resume_offset=1923072"
      ];
      kernelModules = [
        "k10temp"
        "it87"
        "i2c-dev"
      ];
      supportedFilesystems = ["ntfs"];
    };

    fileSystems."/" = {
      device = "/dev/disk/by-uuid/7d53fa8e-e0ca-46b0-982b-6e75f2b5e35b";
      fsType = "ext4";
    };

    fileSystems."/boot".device = "/dev/disk/by-uuid/DB26-EC58";

    # NTFS is journaled and ntfsck is not a substitute for Windows chkdsk.
    # Skipping the boot-time consistency scan keeps local-fs off the slow path;
    # run `fsck.ntfs -a` manually when unmounted, or use chkdsk from Windows.
    fileSystems."/mnt/windows" = {
      device = "/dev/disk/by-uuid/943AB5D03AB5B01A";
      fsType = "ntfs";
      noCheck = true;
    };

    fileSystems."/mnt/games" = {
      device = "/dev/disk/by-uuid/F69C7E789C7E336B";
      fsType = "ntfs";
      options = ["rw" "windows_names"];
      noCheck = true;
    };

    fileSystems."/home/${config.alexos.owner}/externalUbisoft" = {
      depends = [
        "/home/${config.alexos.owner}"
        "/mnt/games"
      ];
      device = "/mnt/games/Ubisoft";
      fsType = "none";
      options = [
        "bind"
      ];
    };

    swapDevices = [
      {
        device = "/var/lib/swapfile";
        size = 24 * 1024;
      }
    ];

    hardware.cpu.amd.updateMicrocode = true;
  };
}
