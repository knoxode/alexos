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
      "bash"
      "bluetooth"
      "boot"
      "btop"
      "fastfetch"
      "gpu-symlink"
      "harper-shared-lib"
      "hermes"
      "homelab"
      "host"
      "i2c"
      "kernel"
      "memory"
      "network"
      "nh"
      "nvf"
      "opencode"
      "openssh"
      "packages"
      "platform"
      "power-settings"
      "printing"
      "programs"
      "security"
      "shell-aliases"
      "sops"
      "syncthing"
      "system"
      "timezoned"
      "tmux"
      "upower"
      "user"
      "users"
      "virtualisation"
      "wireguard"
      "wireshark"
      "yazi"
      "zsh"
    ];

    gaming = [
      "steam"
      "gamemode"
      "gaming-packages"
    ];

    desktop = [
      "default-apps"
      "desktop-assets"
      "firefox"
      "ghostty"
      "grim"
      "hyprland"
      "nautilus"
      "noctalia"
      "secret-service"
      "spicetify"
      "stylix"
    ];
  };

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
  isPicked = name: lib.hasPrefix "host-" name || lib.hasPrefix "user-" name;
in {
  flake.modules.nixos =
    lib.mapAttrs (bundle: names: {
      imports =
        map (n: inputs.self.modules.nixos.${n}) names
        ++ lib.optional (bundle == "common") inputs.self.modules.nixos.bundle-coverage;
    })
    bundles
    // {
      bundle-coverage = {
        assertions = let
          orphans = lib.filter (n: !(isPicked n) && !(lib.elem n bundled) && !(lib.hasAttr n bundles) && n != "bundle-coverage") (lib.attrNames inputs.self.modules.nixos);
        in [
          {
            assertion = orphans == [];
            message = "NixOS features in no bundle (they would load nowhere): ${toString orphans}. Add them to modules/flake/bundles.nix or import them from a host.";
          }
        ];
      };
    };
}
