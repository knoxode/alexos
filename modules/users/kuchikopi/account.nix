let
  keys = import ../_keys.nix;
in {
  flake.modules.nixos."user-kuchikopi" = {
    alexos.users.kuchikopi = {
      description = "Hajrah Shafique";
      hashedPassword = "$6$VmLAW3ghkUab0nTH$PTKoixhdumNZV6zdZ0T8A7iwpfpanzwdF4fs2Ey08VPtViL/91hlfIIz2c7REKS9Zu09J6r7S1Wgqi8izDfcz.";
      authorizedKeys = keys.shared;
      wallpaper = "wallhaven-7j3lve.png";
      assets = {
        wallpapers = "169r4zscncx3sb7nhxwj1rn5hd4jsinc9g0kpp2zy6bvkrdvmadl";
        profile = "17p5rzmisflr1vfc91ysaacikxr00g31n0laaal261901k8cq8k7";
      };
    };
  };
}
