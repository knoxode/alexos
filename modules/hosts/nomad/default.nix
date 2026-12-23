{
  flake.modules.nixos."host-nomad" = {inputs, ...}: {
    imports = with inputs.self.modules.nixos; [
      desktop
      gated-hardware
      user-shaiikura
      user-kuchikopi
    ];

    alexos.host = {
      gpu = "nvidia-prime";
      gaming = true;
      eacGaming = true;
      razer = true;

      gpuBusIds = {
        intel = "PCI:0:2:0";
        nvidia = "PCI:1:0:0";
      };

      gpuDevices = {
        "intel-igpu" = {
          vendor = "0x8086";
        };
      };
    };

    alexos.hyprland = {
      latitude = 51.75;
      longitude = -1.25;
      policy.primary = "internal";
      keyboards = {
        us = [];
        gb = [
          "razer-razer-blade"
          "razer-razer-blade-1"
          "razer-razer-blade-3"
        ];
      };
    };
  };
}
