{
  flake.modules.nixos."fastfetch" = {lib, ...}: {
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({config, ...}: {
        options.fastfetch.enable = lib.mkEnableOption "the fastfetch config for this account";
        config.files.".config/fastfetch" = lib.mkIf config.fastfetch.enable ./config;
      }));
    };
  };
}
