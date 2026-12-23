# Throwaway VM image for rehearsing alexos-secure-boot. Never deployed.
#
# - Same shared hardware modules as the real hosts, with eacGaming on, so the
#   image has the signed loader, the BORE LTO default and the eac-gaming entry.
# - Firmware is blank (Setup Mode) when booted by scripts/secure-boot-rehearsal.py.
# - Root login by the throwaway key next to this file.
{
  nixpkgs,
  inputs,
  system,
}: let
  rehearsal = nixpkgs.lib.nixosSystem {
    inherit system;
    specialArgs = {inherit inputs;};
    modules = [
      inputs.self.modules.nixos.host
      inputs.self.modules.nixos.boot
      inputs.self.modules.nixos.eac
      inputs.self.modules.nixos.kernel
      inputs.self.modules.nixos.memory
      inputs.self.modules.nixos.platform
      inputs.self.modules.nixos.secure-boot
      ({
        lib,
        pkgs,
        ...
      }: {
        networking.hostName = "sb-rehearsal";
        alexos.host.eacGaming = true;
        nixpkgs.overlays = [inputs.nix-cachyos-kernel.overlays.pinned];

        services.openssh = {
          enable = true;
          settings.PermitRootLogin = "prohibit-password";
        };
        users.users.root.openssh.authorizedKeys.keyFiles = [./secure-boot-rehearsal-key.pub];

        # Serial console for the harness; the stock initrd needs virtio to see the disk.
        boot.kernelParams = ["console=tty0" "console=ttyS0,115200"];
        boot.initrd.availableKernelModules = ["virtio_pci" "virtio_blk"];
        boot.loader.efi.canTouchEfiVariables = lib.mkForce false;
        # The shared memory module uses zswap; the throwaway VM has no swap.
        boot.zswap.dynamicSwap = true;
        environment.systemPackages = with pkgs; [tpm2-tools efibootmgr sbsigntool];
        system.stateVersion = "26.05";
      })
    ];
  };
in
  rehearsal.config.system.build.images.qemu-efi
