# Stylix colours the programs below only through Home Manager. Its templates and
# colour choices are plain functions, so this applies them to the NixOS options.
{
  flake.modules.nixos."stylix" = {
    config,
    inputs,
    lib,
    ...
  }: let
    inherit (config.lib.stylix) colors;
    inherit (config.stylix) fonts;

    # What Stylix would set for a program: the parts of its Home Manager target,
    # each a function of what it needs.
    target = name:
      lib.toList (import "${inputs.stylix}/modules/${name}/hm.nix" {
        inherit lib;
        mkTarget = target: target.config;
      });
    btop = (lib.last (target "btop") {inherit colors;}).programs.btop;
    fzf = (lib.head (target "fzf") {inherit colors;}).programs.fzf.colors;
    yazi =
      (lib.head (target "yazi") {
        inherit colors;
        cfg.boldDirectory = true;
      }).programs.yazi.theme;

    # Points to pixels.
    px = size: builtins.floor (size * 4.0 / 3.0 + 0.5);
  in {
    options.alexos.users = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({name, ...}: {
        config = {
          inherit btop;
          yazi.settings.theme = yazi;
          # The account's main profile; others keep Firefox's own look.
          firefox.profiles.${name}.settings = {
            "font.name.monospace.x-western" = fonts.monospace.name;
            "font.name.sans-serif.x-western" = fonts.sansSerif.name;
            "font.name.serif.x-western" = fonts.serif.name;
            "font.size.monospace.x-western" = px fonts.sizes.terminal;
            "font.size.variable.x-western" = px fonts.sizes.applications;
            "reader.color_scheme" = "custom";
            "reader.custom_colors.background" = colors.withHashtag.base00;
            "reader.custom_colors.foreground" = colors.withHashtag.base05;
            "reader.custom_colors.selection-highlight" = colors.withHashtag.base04;
            "reader.custom_colors.unvisited-links" = colors.withHashtag.base0D;
            "reader.custom_colors.visited-links" = colors.withHashtag.base0E;
          };
        };
      }));
    };

    config = {
      programs.tmux.extraConfig = lib.mkBefore ''
        source-file ${colors {
          templateRepo = inputs.stylix.inputs.tinted-tmux;
          target = "base16";
        }}
      '';

      environment.variables.FZF_DEFAULT_OPTS = "--color ${lib.concatStringsSep "," (lib.mapAttrsToList (name: value: "${name}:${value}") fzf)}";
    };
  };
}
