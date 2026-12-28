{
  flake.modules.nixos.host-nomad = {lib, ...}: {
    boot = {
      initrd = {
        availableKernelModules = ["xhci_pci" "ahci" "nvme" "usbhid" "usb_storage" "sd_mod"];
        # The boot splash needs the panel's driver. Loaded later, it leaves the screen
        # black until just before the login screen.
        kernelModules = ["i915"];
      };
      # Hibernation: resume from the /var/lib/swapfile (see swapDevices below).
      # resumeDevice is the partition holding it; resume_offset is its first
      # 4K block. If the swapfile is ever deleted+recreated, recompute with:
      #   sudo filefrag -v /var/lib/swapfile | sed -n '4p'
      resumeDevice = "/dev/disk/by-uuid/723eb7d0-f5f2-4324-b196-b755d7510174";
      kernelParams = [
        "resume_offset=4143104"
        # The BIOS turns SGX off, and nothing here uses it.
        "nosgx"
        # Skip the check for TDX, a server feature this CPU lacks. The name belongs to
        # one kernel build; after an update, a stale one does nothing. Find the new
        # one with: sudo grep -o '__initstub.*tdx_enable.*' /proc/kallsyms
        "initcall_blacklist=__initstub__kmod_tdx__577_1316_tdx_enable4"
        # With no errors on screen, the text console would only start as the boot splash
        # ends, and Plymouth crashed when it did. Start it right away instead.
        "fbcon=nodefer"
        # Batch the kernel's RCU cleanup, so an idle CPU is woken less. Only
        # offloaded CPUs (rcu_nocbs) do it.
        "rcu_nocbs=all"
        "rcutree.enable_rcu_lazy=1"
      ];
      # Two harmless errors have no fix here: an empty line from the NVIDIA driver, and
      # PNP0B00, from cmos.asl. This keeps all errors below critical in the journal
      # only, so for a boot problem look there: journalctl -k -b -p err.
      consoleLogLevel = 3;
      # The hard-lockup detector wakes every core regularly.
      kernel.sysctl."kernel.nmi_watchdog" = 0;
      kernelModules = [
        "kvm-intel"
      ];
      # The USB-C controller it looks for on the NVIDIA card never answers.
      blacklistedKernelModules = ["ucsi_ccg"];
    };

    fileSystems."/" = {
      device = "/dev/disk/by-uuid/723eb7d0-f5f2-4324-b196-b755d7510174";
      fsType = "ext4";
      # Access-time bookkeeping buys nothing here; drop the metadata churn.
      options = ["noatime"];
    };

    fileSystems."/boot".device = "/dev/disk/by-uuid/54C2-C17F";

    swapDevices = [
      {
        device = "/var/lib/swapfile";
        size = 24 * 1024;
      }
    ];

    hardware.cpu.intel.updateMicrocode = true;

    # Turing needs fine-grained runtime D3 explicitly: the driver default (0x03)
    # disables RTD3 on pre-Ampere GPUs, which lets the dGPU suspend when unused.
    # Verified 2026-12-20 on the RTX 2060 with the stock 620.85.02 open module:
    # "Runtime D3 status: Enabled (fine-grained)", runtime_status "suspended".
    hardware.nvidia.powerManagement.finegrained = true;

    # Let the Ethernet chip sleep while no cable is in. Awake, it keeps the CPU
    # package above C6 (measured 2026-12-28: C6 and C8 reached only with this).
    services.udev.extraRules = ''
      ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x10ec", ATTR{device}=="0x8168", ATTR{power/control}="auto"

      # The SATA controller has no drive, so let it sleep too: first its ports,
      # then the controller. A drive added later keeps it awake by itself.
      ACTION=="add", SUBSYSTEM=="ata_port", KERNELS=="0000:00:17.0", ATTR{device/power/control}="auto"
      ACTION=="add", SUBSYSTEM=="pci", KERNEL=="0000:00:17.0", ATTR{power/control}="auto"
    '';

    # Less voltage at the same speed. If nomad crashes, boot the previous
    # generation and use a smaller offset. A BIOS update may lock this.
    services.undervolt = {
      enable = true;
      coreOffset = -50;
    };
    # Kernel lockdown refuses the register writes there.
    specialisation.eac-gaming.configuration.services.undervolt.enable = lib.mkForce false;
  };
}
