# Platform defaults shared by every host.
#
# - The target platform comes from `system` in flake.nix, so hosts do not set
#   nixpkgs.hostPlatform themselves.
# - not-detected.nix is the stock hardware-scan module: it enables the
#   redistributable firmware and the common storage and USB initrd modules.
# - DHCP on every interface by default.
{
  flake.modules.nixos."platform" = {
    lib,
    modulesPath,
    ...
  }: {
    imports = [(modulesPath + "/installer/scan/not-detected.nix")];

    networking.useDHCP = lib.mkDefault true;
  };
}
