# Two extra ACPI tables, loaded from the initrd, that let the firmware's own EC
# setup and wake routines finish.
#
# - Both routines copy the clock to the EC, but Linux handles CMOS access only
#   below the clock device, which is the EC's sibling. The read fails and aborts
#   them before they refresh the lid state.
# - cmos.asl makes the handler cover the EC too, which is enough for resume.
# - ec.asl is for boot, where Linux otherwise sets up the EC before it has the
#   handler.
# - They add to the firmware's tables and replace none, so there is no copy of
#   those to go stale after a BIOS update.
# - A generation without this file boots without the tables. eac-gaming ignores
#   them: a locked-down kernel loads no tables from the initrd.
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
        # The kernel reads this archive before it can decompress anything.
        find kernel -exec touch -d @1 {} +
        find kernel | sort | cpio --reproducible -o -H newc -R 0:0 > $out
      '';
  in {
    # After the CPU microcode, which has to come first.
    boot.initrd.prepend = lib.mkAfter ["${tables}"];
  };
}
