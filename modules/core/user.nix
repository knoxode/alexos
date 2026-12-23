{
  flake.modules.nixos."user" = {
    config,
    host,
    lib,
    pkgs,
    inputs,
    username,
    repoRoot,
    ...
  }: let
    sharedExtraGroups = [
      "docker"
      "i2c"
      "video"
      "lp"
      "networkmanager"
      "scanner"
      "wireshark"
    ];

    sharedAuthorizedKeys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILvGiyiyLH76R6eCLm+9+aRJOrhhpog2d5JncPtcd/1v powerskater3@gmail.com"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBZ3gqvZ1XNqBKICDp4q3ILJjDbYqEbYteEHK+9wB1FW powerskater3@gmail.com"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOK15SDpqlZl1jB6flTYJpTzOam4mavCmxKGhmwDZTIm powerskater3@gmail.com"
    ];

    # Shared OpenCode server (paperclip on plex) access to the alexos hosts over
    # WireGuard; private key is in Infisical /stacks/paperclip.
    opencodeServerKeys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBVTvGjW2Uwg2HEBUo8A7vIXMQBUJt0iMRxmn3EDjrys opencode-server@paperclip"
    ];

    primaryExtraGroups =
      sharedExtraGroups
      ++ ["wheel"]
      ++ lib.optionals config.alexos.host.gaming ["gamemode"];

    secondaryExtraGroups =
      sharedExtraGroups
      ++ lib.optionals config.alexos.host.gaming ["gamemode"];
  in {
    imports = [inputs.home-manager.nixosModules.home-manager];
    home-manager = {
      sharedModules = [
        inputs.nvf.homeModules.default
      ];
      useUserPackages = true;
      useGlobalPkgs = true;
      backupFileExtension = "backup";
      extraSpecialArgs = {
        inherit inputs username host repoRoot;
        hostConfig = config.alexos.host;
      };
      users.${username} = {
        home = {
          username = username;
          homeDirectory = "/home/${username}";
          stateVersion = "23.11";
        };
        imports = [inputs.self.modules.homeManager."user-${username}"];
      };
      users.kuchikopi = {
        home = {
          username = "kuchikopi";
          homeDirectory = "/home/kuchikopi";
          stateVersion = "23.11";
        };
        imports = [inputs.self.modules.homeManager.user-kuchikopi];
      };
    };

    users = {
      mutableUsers = false;
      users = {
        ${username} = {
          hashedPassword = "$6$14MwOQmWC/c0B5Uf$asW2FXs8oG8imtSPs9nLaXnZk1VKduLYz5l6TGBqLS8H64sWmONDOhUlTpHZ8HEl/UsKjD1SoGPyUECAju55z0";
          isNormalUser = true;
          description = "Alex Ryder";
          shell = pkgs.zsh;
          extraGroups = primaryExtraGroups;
          ignoreShellProgramCheck = true;
          openssh.authorizedKeys.keys = sharedAuthorizedKeys ++ opencodeServerKeys;
          linger = true;
        };
        kuchikopi = {
          hashedPassword = "$6$VmLAW3ghkUab0nTH$PTKoixhdumNZV6zdZ0T8A7iwpfpanzwdF4fs2Ey08VPtViL/91hlfIIz2c7REKS9Zu09J6r7S1Wgqi8izDfcz.";
          isNormalUser = true;
          description = "Hajrah Shafique";
          extraGroups = secondaryExtraGroups;
          shell = pkgs.zsh;
          ignoreShellProgramCheck = true;
          openssh.authorizedKeys.keys = sharedAuthorizedKeys;
        };
        root = {
          shell = pkgs.zsh;
          hashedPassword = "$6$re41R8kMD0bE.pPA$msbTYZQbZ0syZcicbHlHrqWXlxGii7IbwOEW1ORNHuEkiIma2pjV4eynsFo46K.MQQ8jg1gth7zgf6JW9bFjB0";
          description = lib.mkForce "Root";
        };
      };
    };
    nix.settings.allowed-users = [username "kuchikopi"];
  };
}
