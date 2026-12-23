{
  # Hybrid Intel + NVIDIA offload. The host sets the bus IDs
  # (hardware.nvidia.prime.intelBusId and nvidiaBusId): they are facts about
  # that machine, and NixOS refuses to build without them.
  flake.modules.nixos."gpu-nvidia-prime" = {inputs, ...}: {
    imports = with inputs.self.modules.nixos; [gpu-intel gpu-nvidia];

    hardware.nvidia.prime.offload = {
      enable = true;
      enableOffloadCmd = true;
    };
  };
}
