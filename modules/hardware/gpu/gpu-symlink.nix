{
  flake.modules.nixos."gpu-symlink" = {
    config,
    lib,
    ...
  }: let
    gpuRules = builtins.concatStringsSep "\n" (
      lib.mapAttrsToList (name: attrs: ''
        KERNEL=="card*", \
        SUBSYSTEM=="drm", \
        SUBSYSTEMS=="pci", \
        ATTRS{vendor}=="${attrs.vendor}", \
        SYMLINK+="dri/${name}"
      '')
      config.alexos.gpu.devices
    );
  in {
    options.alexos.gpu.devices = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options.vendor = lib.mkOption {
          type = lib.types.str;
          description = "PCI vendor ID, for example 0x10de.";
        };
      });
      default = {};
      description = "GPU devices mapped to stable /dev/dri symlink names.";
    };

    config.services.udev.extraRules = gpuRules;
  };
}
