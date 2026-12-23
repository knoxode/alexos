{
  flake.modules.nixos."host-nomad" = {inputs, ...}: {
    imports = with inputs.self.modules.nixos; [
      desktop
      gated-hardware
      gpu-nvidia-prime
      user-shaiikura
      user-kuchikopi
    ];

    alexos.host = {
      gaming = true;
      eacGaming = true;
      razer = true;
    };

    alexos.gpu.devices."intel-igpu".vendor = "0x8086";

    # Bus IDs of this machine's two GPUs, for PRIME offload.
    hardware.nvidia.prime = {
      intelBusId = "PCI:0:2:0";
      nvidiaBusId = "PCI:1:0:0";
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
