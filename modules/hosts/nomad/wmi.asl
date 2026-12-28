// See acpi.nix. Turns off the WMI device: the firmware lists a method there that it
// does not have, and no driver uses the rest.
DefinitionBlock ("", "SSDT", 2, "ALEXOS", "WMIOFF", 1)
{
    External (\_SB.AMW0, DeviceObj)
    Scope (\_SB.AMW0)
    {
        Name (_STA, Zero)
    }
}
