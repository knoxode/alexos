{
  flake.modules.nixos."host" = {lib, ...}: {
    options.alexos.host = {
      formFactor = lib.mkOption {
        type = lib.types.enum ["desktop" "laptop"];
        default = "laptop";
        description = "Host form factor; drives power and peripheral defaults.";
      };
    };
  };
}
