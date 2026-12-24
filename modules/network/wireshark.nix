{
  flake.modules.nixos.common = {pkgs, ...}: {
    programs.wireshark = {
      enable = true;
      package = pkgs.wireshark;
    };
  };
}
