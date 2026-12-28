# Extra ACPI tables, loaded from the initrd, for what nomad's firmware gets wrong.
# They only add to the firmware's tables, so there is no copy of those to go stale
# after a BIOS update. A generation without this file boots without them.
#
# - cmos.asl: on resume and at boot the EC copies the clock from CMOS, but Linux
#   handles CMOS access only below the clock device, which is the EC's sibling. The
#   read fails and aborts the firmware's setup and wake routines before they refresh
#   the lid state. This makes Linux put its handler on the EC.
# - ec.asl: at boot, Linux otherwise sets up the EC before it has the handler.
# - wmi.asl: turns off a WMI device that lists a method it does not have.
# - `journalctl -k -b` should show no "ACPI Error" lines naming RTEC, _REG or _WAK.
{
  flake.modules.nixos.host-nomad = {
    lib,
    pkgs,
    ...
  }: let
    tables =
      pkgs.runCommand "nomad-acpi-tables.cpio" {
        nativeBuildInputs = [pkgs.acpica-tools pkgs.cpio];
      } ''
        mkdir -p kernel/firmware/acpi
        iasl -p kernel/firmware/acpi/cmos ${./cmos.asl}
        iasl -p kernel/firmware/acpi/ec ${./ec.asl}
        iasl -p kernel/firmware/acpi/wmi ${./wmi.asl}
        # The kernel reads this archive before it can decompress anything.
        find kernel -exec touch -d @1 {} +
        find kernel | sort | cpio --reproducible -o -H newc -R 0:0 > $out
      '';
  in {
    boot = {
      # After the CPU microcode, which has to come first.
      initrd.prepend = lib.mkAfter ["${tables}"];

      # The firmware's only thermal zone reads a fixed 27.8 C and gives no critical
      # limit. The CPU still protects itself.
      kernelParams = ["thermal.crt=-1"];
    };

    # A locked-down kernel loads no tables from the initrd. Without them the lid stays
    # marked closed after resume and logind suspends again, so report it as open.
    specialisation.eac-gaming.configuration.boot.kernelParams = ["button.lid_init_state=open"];
  };
}
