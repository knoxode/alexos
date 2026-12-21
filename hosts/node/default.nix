{...}: {
  imports = [
    ./hardware.nix
  ];
  alexos.host = {
    # Not migrated yet: moving the loader needs someone at the machine.
    bootloader = "grub";
    formFactor = "desktop";
    gpu = "nvidia";
    gaming = true;
    # Needs systemd-boot: switch this and bootloader together.
    eacGaming = false;
    razer = true;
    openrgb = true;
    coolercontrol = true;
    nvidiaOc = true;
    nvidiaContainerToolkit = true;
    suspendOnIdle = false;
    wifiPowersave = false;

    gpuDevices = {
      "nvidia-dgpu" = {
        vendor = "0x10de";
      };
    };

    hyprland = {
      latitude = 51.75;
      longitude = -1.25;
      keyboards = {
        us = [
          "razer-razer-huntsman-mini"
          "razer-razer-huntsman-mini-keyboard"
        ];
        gb = [];
      };
    };
  };
}
