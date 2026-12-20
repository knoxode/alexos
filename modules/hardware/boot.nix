# Boot policy shared by every host.
#
# - Hosts only add the ESP device, plus anything that follows from the machine
#   (e.g. a lower configurationLimit for a small ESP).
# - systemd-boot copies each kernel and initrd onto the ESP (about 75 MB per
#   distinct generation), so configurationLimit caps the kept entries. Hosts
#   with an ESP under 1 GiB lower it.
# - timeout 5 is long enough to catch the menu and pick a specialisation.
# - /boot masks are 0077: systemd-boot keeps its random seed there.
{lib, ...}: {
  boot.loader = {
    systemd-boot = {
      enable = lib.mkDefault true;
      configurationLimit = lib.mkDefault 5;
    };
    efi.canTouchEfiVariables = true;
    timeout = 5;
  };

  fileSystems."/boot" = {
    fsType = "vfat";
    options = ["fmask=0077" "dmask=0077"];
  };
}
