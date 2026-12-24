{lib, ...}: {
  flake.wrappers.fastfetch = {wlib, ...}: {
    imports = [wlib.wrapperModules.fastfetch];
    settings = lib.mkMerge [
      (lib.importJSON ./config.json)
      {logo.source = "${./Nixos.png}";}
    ];
  };
}
