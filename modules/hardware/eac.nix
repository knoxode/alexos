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
# - services.epic-eac only prepares NixOS (nix-ld, polkit, unit directories) so
#   Epic's own installer can add the EAC service when a game first asks for it.
# - The official Epic Games launcher is installed in the specialisation only;
#   the games it installs live in the home directory and are shared.
# - Resume is cleared in the specialisation: the initrd cannot resume under
#   lockdown, and the attempt only logs a failed unit.
{
  flake.modules.nixos."eac" = {
    config,
    inputs,
    lib,
    ...
  }: {
    imports = with inputs.nix-cachyos-kernel.nixosModules; [
      cachyos-eac
      epic-eac
    ];

    config = lib.mkIf config.alexos.host.eacGaming {
      cachyos-eac.enableBootloader = true;

      specialisation.eac-gaming.configuration = {
        lib,
        pkgs,
        ...
      }: {
        cachyos-eac.enable = true;
        services.epic-eac.enable = true;
        environment.systemPackages = [pkgs.epic-games-launcher];
        hardware.openrazer.enable = lib.mkForce false;
        boot.resumeDevice = lib.mkForce "";
      };
    };
  };
}
