{
  flake.modules.nixos."host" = {lib, ...}: {
    options.alexos.host = {
      formFactor = lib.mkOption {
        type = lib.types.enum ["desktop" "laptop"];
        default = "laptop";
        description = "Host form factor; drives power and peripheral defaults.";
      };

      keepGenerations = lib.mkOption {
        type = lib.types.ints.positive;
        default = 3;
        description = ''
          System generations kept by garbage collection (nh clean --keep), and
          nothing else: no age rule. The boot menu lists at most this many,
          capped at 5 to bound ESP use, so every listed entry survives the next
          clean.
        '';
      };

      bootloader = lib.mkOption {
        type = lib.types.enum ["systemd-boot" "grub"];
        default = "systemd-boot";
        description = ''
          Boot loader for this host. "grub" is a transitional setting for hosts
          that have not yet been migrated by hand; the migration needs someone at
          the machine, so a rebuild must never change it silently. Remove the
          grub branch in modules/hardware/boot/boot.nix once every host is migrated.
        '';
      };

      razer = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable Razer peripheral support (OpenRazer, Polychromatic).";
      };

      openrgb = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Run OpenRGB. Kept off on laptops to preserve package C-states.";
      };

      coolercontrol = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Run coolercontrol. Desktop-only: its NVML handle blocks RTD3.";
      };

      nvidiaOc = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Run the nvidia_oc overclocking service.";
      };

      suspendOnIdle = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Suspend the session on idle.";
      };

      wifiPowersave = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Allow Wi-Fi powersave on battery; AC power disables it. False keeps it off everywhere.";
      };

      printing = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable CUPS and ipp-usb.";
      };

      autoUpdate = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Apply CI-validated origin/main updates automatically.";
      };
    };
  };
}
