{host, ...}: {
  imports = [
    ../hosts/${host}
    ../modules/drivers
    ../modules/hardware
    ../modules/hyprland
    ../modules/core
  ];
}
