# An extra ACPI table, loaded from the initrd, that lets the firmware's wake
# routine finish.
#
# - The EC reads the clock's CMOS on every resume, but Linux handles CMOS access
#   only below the clock device, which is the EC's sibling. The read fails and
#   aborts _WAK before it refreshes the lid state.
# - The table adds one name and replaces nothing, so there is no copy of the
#   firmware's own tables to go stale after a BIOS update.
# - A generation without this file boots without the table. eac-gaming ignores it:
#   a locked-down kernel loads no tables from the initrd.
# - On resume, `journalctl -k -b` should show no "ACPI Error" lines naming RTEC or _WAK.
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
        # The kernel reads this archive before it can decompress anything.
        find kernel -exec touch -d @1 {} +
        find kernel | sort | cpio --reproducible -o -H newc -R 0:0 > $out
      '';
  in {
    # After the CPU microcode, which has to come first.
    boot.initrd.prepend = lib.mkAfter ["${tables}"];
  };
}
