{
  flake.modules.nixos."user" = {
    config,
    host,
    inputs,
    lib,
    pkgs,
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
      ++ lib.optionals config.alexos.host.gaming ["gamemode"]
      ++ u.extraGroups;
  in {
    imports = [inputs.home-manager.nixosModules.home-manager];

    home-manager = {
      sharedModules = [
        inputs.nvf.homeModules.default
      ];
      useUserPackages = true;
      useGlobalPkgs = true;
      backupFileExtension = "backup";
      extraSpecialArgs = {inherit inputs host;};
      users =
        lib.mapAttrs (name: _: {
          home = {
            username = name;
            homeDirectory = "/home/${name}";
            stateVersion = "23.11";
          };
          imports = [inputs.self.modules.homeManager."user-${name}"];
        })
        cfg.users;
    };

    users = {
      mutableUsers = false;
      users =
        lib.mapAttrs (_: u: {
          inherit (u) hashedPassword description linger;
          isNormalUser = true;
          shell = pkgs.zsh;
          extraGroups = groupsFor u;
          ignoreShellProgramCheck = true;
          openssh.authorizedKeys.keys = u.authorizedKeys;
        })
        cfg.users
        // {
          root = {
            shell = pkgs.zsh;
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
