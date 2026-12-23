{
  flake.modules.nixos."printing" = {
    config,
    lib,
    pkgs,
    ...
  }: {
    options.alexos.host = {
      printing = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable CUPS and ipp-usb.";
      };
    };

    config = {
      services = {
        printing = {
          enable = config.alexos.host.printing;
          # Legacy network-printer broadcast discovery; no queue needs it and it
          # is a repeated CVE source. CUPS is socket-activated anyway.
          browsed.enable = false;
          drivers = [
            pkgs.hplipWithPlugin
          ];
        };
        ipp-usb.enable = config.alexos.host.printing;
      };
    };
  };
}
