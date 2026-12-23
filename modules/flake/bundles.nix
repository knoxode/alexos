{
  inputs,
  lib,
  ...
}: let
  # What a host carries. `common` is added to every host by hosts.nix; hosts
  # list the others (and any feature of their own) in their imports.
  # Features named in neither a bundle nor `optional` would load nowhere, so
  # `common` asserts there are none. host-* and user-* modules are picked by
  # name, never bundled.
  bundles = {
    common = [
      "aos"
      "audio"
      "auto-update"
      "avahi"
      "bluetooth"
      "boot"
      "gpu-symlink"
      "homelab"
      "host"
      "i2c"
      "kernel"
      "memory"
      "network"
      "nh"
      "openssh"
      "packages"
      "platform"
      "power-settings"
      "printing"
      "programs"
      "security"
      "sops"
      "syncthing"
      "system"
      "timezoned"
      "upower"
      "user"
      "users"
      "virtualisation"
      "wireguard"
      "wireshark"
      "zsh"
    ];

    gaming = [
      "steam"
      "gamemode"
      "gaming-packages"
    ];

    desktop = [
      "hyprland"
      "nautilus"
      "noctalia-greeter"
      "secret-service"
      "spicetify"
      "stylix"
    ];
  };

  # Home Manager features every account gets, bundled the same way. A feature
  # with a NixOS feature of the same name (zsh, stylix, homelab) is brought in
  # by that NixOS feature instead. user-* modules are picked per account, and
  # so are the homeOptional features below: a user lists them by name in
  # modules/users/<name>/features.nix.
  homeBundles = {
    common = [
      "bash"
      "harper-shared-lib"
      "home-base"
      "nvf"
      "shell-aliases"
      "tmux"
    ];

    desktop = [
      "default-apps"
      "desktop-assets"
      "ghostty"
      "grim"
      "noctalia"
    ];
  };

  homeOptional = [
    "btop"
    "fastfetch"
    "opencode"
    "yazi"
  ];

  # Opt-in features: a host imports them by name, so they belong to no bundle.
  # Listed so the coverage check can tell a deliberate opt-in from a forgotten
  # file; a name here that no host imports is available for a new machine.
  optional = [
    "coolercontrol"
    "eac"
    "gpu-amd"
    "gpu-intel"
    "gpu-nvidia"
    "gpu-nvidia-prime"
    "nvidia-container-toolkit"
    "nvidia-oc"
    "openrgb"
    "razer"
    "secure-boot"
    "vm-guest"
  ];

  bundled = lib.concatLists (lib.attrValues bundles) ++ optional;
  homeBundled = lib.concatLists (lib.attrValues homeBundles) ++ homeOptional;
  isPicked = name: lib.hasPrefix "host-" name || lib.hasPrefix "user-" name;
in {
  flake.modules.nixos =
    lib.mapAttrs (bundle: names: {
      imports =
        map (n: inputs.self.modules.nixos.${n}) names
        ++ lib.optional (bundle == "common") inputs.self.modules.nixos.bundle-coverage;
      home-manager.sharedModules = map (n: inputs.self.modules.homeManager.${n}) (homeBundles.${bundle} or []);
    })
    bundles
    // {
      bundle-coverage = {
        assertions = let
          orphans = lib.filter (n: !(isPicked n) && !(lib.elem n bundled) && !(lib.hasAttr n bundles) && n != "bundle-coverage") (lib.attrNames inputs.self.modules.nixos);
          homeOrphans = lib.filter (n: !(isPicked n) && !(lib.elem n homeBundled) && !(lib.hasAttr n inputs.self.modules.nixos)) (lib.attrNames inputs.self.modules.homeManager);
        in [
          {
            assertion = orphans == [];
            message = "NixOS features in no bundle (they would load nowhere): ${toString orphans}. Add them to modules/flake/bundles.nix or import them from a host.";
          }
          {
            assertion = homeOrphans == [];
            message = "Home Manager features in no bundle and with no NixOS feature of the same name: ${toString homeOrphans}. Add them to homeBundles or homeOptional in modules/flake/bundles.nix.";
          }
        ];
      };
    };
}
