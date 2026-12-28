// See acpi.nix. Marks the LPC bridge as a CMOS clock, so that Linux installs its
// CMOS handler there and it covers both the clock and the EC below it.
DefinitionBlock ("", "SSDT", 2, "ALEXOS", "CMOSFIX", 1)
{
    External (\_SB.PCI0.LPCB, DeviceObj)
    Scope (\_SB.PCI0.LPCB)
    {
        Name (_CID, "PNP0B00")
    }
}
