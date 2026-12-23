# Boot policy shared by every host.
#
# - alexos.host.bootloader picks the loader; systemd-boot is the default and
#   the target for every host. "grub" is transitional (see the option below).
# - Hosts only add the ESP device, plus anything that follows from the machine
#   (e.g. a lower configurationLimit for a small ESP).
# - systemd-boot copies each kernel and initrd onto the ESP (about 75 MB per
#   distinct generation), so configurationLimit caps the entries at
#   min(alexos.host.keepGenerations, 5): never more than garbage collection
#   keeps, never more than 5.
# - timeout 5 is long enough to catch the menu and pick a specialisation.
# - /boot masks are 0077: systemd-boot keeps its random seed there.
# - systemd-boot has no pixel-resolution setting, only consoleMode (the text
#   grid). "max" takes the firmware's highest mode, which is the panel's native
#   grid; the graphical splash uses the display's own mode.
# - Plymouth (animated splash, quiet boot) comes with systemd-boot, so it reaches a
#   host only when that host is migrated by hand; it is not applied to the
#   GRUB hosts, where it would change the LUKS unlock path unattended.
# - Windows on the same ESP (node) is detected by systemd-boot itself; the
#   boot.loader.systemd-boot.windows option is only for a separate ESP.
{
  flake.modules.nixos."boot" = {
    config,
    lib,
    pkgs,
    ...
  }: let
    loader = config.alexos.host.bootloader;
  in {
    options.alexos.host = {
      bootloader = lib.mkOption {
        type = lib.types.enum ["systemd-boot" "grub"];
        default = "systemd-boot";
        description = ''
          Boot loader for this host. "grub" is a transitional setting for hosts
          that have not yet been migrated by hand; the migration needs someone at
          the machine, so a rebuild must never change it silently. Remove the
          grub branch in modules/hardware/boot/boot.nix once every host is migrated.
        '';
      };
    };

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
      }

      (lib.mkIf (loader == "systemd-boot") {
        boot.loader.systemd-boot = {
          enable = true;
          configurationLimit = lib.min config.alexos.host.keepGenerations 5;
          consoleMode = "max";
        };

        boot.plymouth = {
          enable = true;
          # Animated owl (adi1090x) with the NixOS snowflake under it; see
          # packages/plymouth-owl-nixos.nix. The stock nixos-bgrt theme is
          # the plain-logo alternative.
          theme = "owl-nixos";
          themePackages = [(pkgs.callPackage ../../../packages/plymouth-owl-nixos.nix {})];
        };
        boot.kernelParams = ["quiet"];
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
  };
}
