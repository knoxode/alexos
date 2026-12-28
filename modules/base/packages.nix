{
  flake.modules.nixos.common = {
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

    environment.systemPackages = with pkgs; [
      adwaita-icon-theme
      age
      bash-language-server
      brightnessctl
      cifs-utils
      claude-code
      ddcutil
      # Pinned; see nixpkgs-devenv in flake.nix.
      inputs.nixpkgs-devenv.legacyPackages.${pkgs.stdenv.hostPlatform.system}.devenv
      inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.dashlane-cli
      discord-canary
      easyeffects
      (pkgs.callPackage ../../packages/fiji.nix {})
      gh
      gimp3
      git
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
      mupdf
      nautilus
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
      typst
      tree
      unzip
      vlc
      winboat
      zoom-us
    ];
  };
}
