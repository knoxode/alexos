// See acpi.nix. Marks the EC as a CMOS clock too, so that Linux installs its CMOS
// handler there. Linux installs it once, on the first such device it scans, so the
// real clock has to wait for the EC.
DefinitionBlock ("", "SSDT", 2, "ALEXOS", "CMOSFIX", 2)
{
    External (\_SB.PCI0.LPCB.EC0, DeviceObj)
    External (\_SB.PCI0.LPCB.RTC, DeviceObj)

    Scope (\_SB.PCI0.LPCB.EC0)
    {
        Name (_CID, "PNP0B00")
    }

    Scope (\_SB.PCI0.LPCB.RTC)
    {
        Name (_DEP, Package () { \_SB.PCI0.LPCB.EC0 })
    }
}
