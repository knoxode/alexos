{
  flake.modules.nixos."grim" = {lib, ...}: {
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        config.files.".config/grim" = ./config;
      });
    };
  };
}
