{
  # Off on laptops: OpenRGB's device polling (~700 wakeups/s) keeps the CPU out
  # of deep package C-states, costing ~5 W for no benefit; the Razer keyboard
  # runs through openrazer. Desktops (node) import it.
  flake.modules.nixos."openrgb" = {
    services.hardware.openrgb.enable = true;
  };
}
