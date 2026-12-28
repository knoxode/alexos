/*
 * See acpi.nix. Describes the EC, so that Linux knows it from the start and runs
 * its setup method after the device scan, when the CMOS handler exists. Ports from
 * EC0._CRS; the GPE is what Linux logs for this EC ("ACPI: EC: GPE=0xb").
 */
[0004]                          Signature : "ECDT"
[0004]                       Table Length : 00000000
[0001]                           Revision : 01
[0001]                           Checksum : 00
[0006]                             Oem ID : "ALEXOS"
[0008]                       Oem Table ID : "ECDESC"
[0004]                       Oem Revision : 00000001
[0004]                    Asl Compiler ID : "INTL"
[0004]              Asl Compiler Revision : 00000000

[0012]            Command/Status Register : [Generic Address Structure]
[0001]                           Space ID : 01 [SystemIO]
[0001]                          Bit Width : 08
[0001]                         Bit Offset : 00
[0001]               Encoded Access Width : 00 [Undefined/Legacy]
[0008]                            Address : 0000000000000066

[0012]                      Data Register : [Generic Address Structure]
[0001]                           Space ID : 01 [SystemIO]
[0001]                          Bit Width : 08
[0001]                         Bit Offset : 00
[0001]               Encoded Access Width : 00 [Undefined/Legacy]
[0008]                            Address : 0000000000000062

[0004]                                UID : 00000000
[0001]                         GPE Number : 0B
[0014]                           Namepath : "\_SB.PCI0.LPCB.EC0"
