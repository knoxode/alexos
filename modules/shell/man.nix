# Coloured man pages. `man` alone opens a searchable list of every page with a
# preview; `man-nixos` does the same for the NixOS options.
{
  flake.wrappers.zsh = {
    pkgs,
    lib,
    ...
  }: {
    zshAliases = {
      # Named man, so that completion still knows it.
      man = lib.getExe (pkgs.writeShellApplication {
        name = "man";
        runtimeInputs = with pkgs; [bat bat-extras.batman fzf less man-db];
        text = ''exec batman "$@"'';
      });

      # The options come ready-made from nix-search-tv, so the NixOS manual is not
      # built on every switch (documentation.nixos in modules/base/system.nix).
      man-nixos = lib.getExe (pkgs.writeShellApplication {
        name = "man-nixos";
        runtimeInputs = with pkgs; [fzf less nix-search-tv];
        text = ''
          preview="nix-search-tv preview --indexes nixos {}"
          nix-search-tv print --indexes nixos \
            | fzf --reverse --query "$*" --preview "$preview" --bind "enter:become($preview | less -R)"
        '';
      });
    };
  };

  # The index the list of pages comes from. Made in the background after a switch,
  # not as part of it.
  flake.modules.nixos.common.documentation.man.cache = {
    enable = true;
    generateAtRuntime = true;
  };
}
