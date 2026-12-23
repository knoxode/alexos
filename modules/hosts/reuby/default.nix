{
  flake.modules.nixos."host-reuby" = {inputs, ...}: {
    imports = with inputs.self.modules.nixos; [
      desktop
      gated-hardware
      user-shaiikura
      user-kuchikopi
    ];

    alexos.host = {
      # Not migrated yet: moving the loader needs someone at the machine.
      bootloader = "grub";

      gpuDevices = {
        "intel-igpu" = {
          vendor = "0x8086";
        };
      };
    };

    alexos.hyprland = {
      latitude = 51.75;
      longitude = -1.25;
      keyboards = {
        us = [];
        gb = [
          "at-translated-set-2-keyboard"
          "royuan-gaming-kb"
          "dell-kb216-wired-keyboard"
          "dell-kb216-wired-keyboard-consumer-control"
          "dell-kb216-wired-keyboard-system-control"
        ];
      };
    };
  };
}
