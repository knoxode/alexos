{
  flake.modules.nixos.common = {
    config,
    lib,
    ...
  }: let
    cfg = config.alexos;

    # Groups every account gets; the owner also gets wheel.
    baseGroups = [
      "docker"
      "i2c"
      "video"
      "lp"
      "networkmanager"
      "scanner"
      "wireshark"
    ];

    groupsFor = u:
      baseGroups
      ++ lib.optional u.owner "wheel"
      ++ u.extraGroups;
  in {
    users = {
      mutableUsers = false;
      users =
        lib.mapAttrs (_: u: {
          inherit (u) hashedPassword description linger;
          isNormalUser = true;
          shell = config.wrappers.zsh.wrapper;
          extraGroups = groupsFor u;
          ignoreShellProgramCheck = true;
          openssh.authorizedKeys.keys = u.authorizedKeys;
        })
        cfg.users
        // {
          root = {
            shell = config.wrappers.zsh.wrapper;
            hashedPassword = "$6$re41R8kMD0bE.pPA$msbTYZQbZ0syZcicbHlHrqWXlxGii7IbwOEW1ORNHuEkiIma2pjV4eynsFo46K.MQQ8jg1gth7zgf6JW9bFjB0";
            description = lib.mkForce "Root";
          };
        };
    };

    # Owner first, then the rest, so the generated nix.conf reads as before.
    nix.settings.allowed-users =
      [cfg.owner] ++ lib.filter (n: n != cfg.owner) (lib.attrNames cfg.users);
  };
}
