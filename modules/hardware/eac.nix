# eac-gaming: boot entry running CachyOS's signed EAC kernel, so anti-cheat
# accepts it. Enabled per host with alexos.host.eacGaming.
#
# - The signed systemd-boot is installed for the whole system. The default
#   kernel stays the BORE LTO build; only the specialisation boots the EAC one.
# - The EAC kernel enforces module signatures (module.sig_enforce=1), so
#   OpenRazer cannot load there and the EAC module forbids it as an extra
#   module. It is turned off inside the specialisation only.
# - lockdown=integrity in the EAC kernel removes hibernation. Suspend works.
# - NVIDIA needs no override: the EAC kernel set ships a signed module of the
#   same version as the stock production driver.
{
  config,
  inputs,
  lib,
  ...
}: {
  imports = [inputs.nix-cachyos-kernel.nixosModules.cachyos-eac];

  config = lib.mkIf config.alexos.host.eacGaming {
    cachyos-eac.enableBootloader = true;

    specialisation.eac-gaming.configuration = {lib, ...}: {
      cachyos-eac.enable = true;
      hardware.openrazer.enable = lib.mkForce false;
    };
  };
}
