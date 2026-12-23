{
  flake.modules.nixos."packages" = {
    config,
    lib,
    pkgs,
    inputs,
    ...
  }: let
    snapgene = pkgs.callPackage ../../packages/snapgene.nix {};
    # Newest SnapGene major seen, kept current by scripts/bump-snapgene.sh.
    latestSnapgeneMajor = lib.toInt (lib.removeSuffix "\n" (builtins.readFile ../../packages/snapgene-latest-major));
    snapgeneMajor = lib.toInt (lib.versions.major snapgene.version);
  in {
    warnings = lib.optional (snapgeneMajor < latestSnapgeneMajor) ''
      SnapGene ${toString latestSnapgeneMajor} is out; alexos packages ${snapgene.version}.
      Read https://www.snapgene.com/updates, then run scripts/bump-snapgene.sh --major.
    '';

    fonts.packages = with pkgs; [
      #Fonts
      corefonts
      gelasio
      nerd-fonts.jetbrains-mono
      nerd-fonts.droid-sans-mono
      nerd-fonts.symbols-only
      roboto
      roboto-mono
      roboto-flex
      roboto-serif
    ];

    environment.systemPackages = with pkgs;
      [
        adwaita-icon-theme
        age
        bash-language-server
        brightnessctl
        cifs-utils
        codex
        claude-code
        ddcutil
        inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.dashlane-cli
        direnv
        discord-canary
        easyeffects
        fastfetch
        (pkgs.callPackage ../../packages/fiji.nix {})
        gh
        ghostty
        gimp3
        git
        grim
        tuigreet
        grimblast
        hyprpicker
        hyprsunset
        igv
        infisical
        inkscape
        jellyfin-desktop
        jq
        kdePackages.gwenview
        libreoffice
        lm_sensors
        lsof
        lxqt.lxqt-policykit
        mupdf
        nautilus
        nix-direnv
        nix-search-tv
        nix-prefetch-git
        obsidian
        os-prober
        powertop
        qalculate-qt
        ripgrep
        socat
        ssh-to-age
        sshfs
        snapgene
        swappy
        syncthing
        typst
        tree
        unzip
        vlc
        winboat
        wl-clipboard
        zoom-us
      ]
      ++ lib.optionals config.alexos.host.razer [polychromatic]
      ++ lib.optionals config.alexos.host.gaming [
        mangohud
        # Default bundles jdk25+21+17+8 (~1.6 GiB); Minecraft downloads its
        # own JRE at runtime, so keep only one for the system Java setting.
        (prismlauncher.override {jdks = [jdk21];})
        gamemode
        mesa
      ]
      ++ lib.optionals (config.alexos.host.formFactor == "desktop") [
        coolercontrol.coolercontrol-gui
      ]
      ++ lib.optionals config.alexos.host.nvidiaOc [nvidia_oc];
  };
}
