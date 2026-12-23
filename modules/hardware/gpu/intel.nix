{
  flake.modules.nixos."gpu-intel" = {pkgs, ...}: {
    # OpenGL
    hardware.graphics = {
      extraPackages = with pkgs; [
        intel-media-driver
        intel-vaapi-driver
      ];
    };
  };
}
