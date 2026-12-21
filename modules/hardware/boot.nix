# Boot policy shared by every host.
#
# - alexos.host.bootloader picks the loader; systemd-boot is the default and
#   the target for every host. "grub" is transitional (see host.nix).
# - Hosts only add the ESP device, plus anything that follows from the machine
#   (e.g. a lower configurationLimit for a small ESP).
# - systemd-boot copies each kernel and initrd onto the ESP (about 75 MB per
#   distinct generation), so configurationLimit caps the entries at
#   min(alexos.host.keepGenerations, 5): never more than garbage collection
#   keeps, never more than 5.
# - timeout 5 is long enough to catch the menu and pick a specialisation.
# - /boot masks are 0077: systemd-boot keeps its random seed there.
{
  config,
  lib,
  ...
}: let
  loader = config.alexos.host.bootloader;
in {
  config = lib.mkMerge [
    {
      boot.loader = {
        efi.canTouchEfiVariables = true;
        timeout = 5;
      };

      fileSystems."/boot" = {
        fsType = "vfat";
        options = lib.mkDefault ["fmask=0077" "dmask=0077"];
      };

      assertions = [
        {
          assertion = config.alexos.host.eacGaming -> loader == "systemd-boot";
          message = "alexos.host.eacGaming needs bootloader = \"systemd-boot\".";
        }
      ];
    }

    (lib.mkIf (loader == "systemd-boot") {
      boot.loader.systemd-boot = {
        enable = true;
        configurationLimit = lib.min config.alexos.host.keepGenerations 5;
      };
    })

    # Transitional: unmigrated hosts keep exactly their previous GRUB setup.
    (lib.mkIf (loader == "grub") {
      boot.loader.grub = {
        enable = true;
        efiSupport = true;
        devices = ["nodev"];
        useOSProber = true;
      };
    })
  ];
}
