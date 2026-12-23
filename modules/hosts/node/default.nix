{
  flake.modules.nixos."host-node" = {inputs, ...}: {
    imports = with inputs.self.modules.nixos; [
      desktop
      gated-hardware
      user-shaiikura
      user-kuchikopi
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
    };

    alexos.hyprland = {
      latitude = 51.75;
      longitude = -1.25;
      policy = {
        # Static monitor rules suit node: one fixed Acer. Matched by its
        # primary-monitor description rather than by port.
        dynamicMonitors = false;
        primaryDesc = "Acer Technologies XB273U GX";
        monitorRules = [
          # The Acer is matched by its full EDID description string
          # (port-independent). Hyprland matches `desc:` exactly, not as a
          # prefix: a shorter "desc:Acer Technologies XB273U GX" silently
          # matches nothing, leaving the output on SDR (XRGB8888/srgb) and all
          # cm/bitdepth/supports_hdr fields unused. Verify with:
          #   hyprctl monitors all -j | jq '.[] | {currentFormat, colorManagementPreset}'
          # expected: XBGR2101010 / "hdr".
          {
            output = "desc:Acer Technologies XB273U GX 3052185574200";
            mode = "highrr";
            position = "auto";
            scale = 1;
            bitdepth = 10;
            cm = "hdr";
            supports_hdr = true;
            sdrbrightness = 1.8;
            sdrsaturation = 1.3;
            sdr_min_luminance = 0;
            sdr_max_luminance = 400;
          }
          # Documented fallback rule: applies to any output not matched above.
          # auto-left places it to the left of the Acer regardless of which
          # output is enumerated first (a leading auto-left would be ignored).
          {
            output = "";
            mode = "highrr";
            position = "auto-left";
            scale = 1;
          }
        ];
      };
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
