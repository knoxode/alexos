// See acpi.nix. Marks the LPC bridge as a CMOS clock, so that Linux installs its
// CMOS handler there and it covers both the clock and the EC below it. The EC itself
// is too late: Linux runs its setup method just before it would install the handler.
// Linux also tries to make a clock device of the bridge, and logs that it failed to
// ("Failed to create a platform device for PNP0B00").
DefinitionBlock ("", "SSDT", 2, "ALEXOS", "CMOSFIX", 3)
{
    External (\_SB.PCI0.LPCB, DeviceObj)
    Scope (\_SB.PCI0.LPCB)
    {
        Name (_CID, "PNP0B00")
    }
}
