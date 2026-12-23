{
  flake.modules.nixos.common = {
    config,
    flakeRoot,
    host,
    lib,
    ...
  }: let
    username = config.alexos.owner;
    allDevices = {
      "sync-home" = {
        id = "PVXSOYM-HYHTATF-LOSJWGS-D56LCFN-6UY5RSV-IF3LXUB-F77RLLL-S4DNDAU";
        addresses = ["dynamic"];
      };
      "reuby" = {
        id = "ZZ3X74O-NOFZLCB-TKKZTNR-3UWURQ7-ALFVILU-SR2WBAF-FVC7N4G-POGKYQA";
        addresses = ["dynamic"];
      };
      "nomad" = {
        id = "442IKN5-X36PPVX-KZU62YC-GJLTE6B-KJI4UHH-WVC3SX5-IRJ3NIV-JIGTGQO";
        addresses = ["dynamic"];
      };
      "node" = {
        id = "U4TPYUD-46RNTQA-3CBHJDP-CS256ZW-2YUWR3J-F3L3XD3-HALBNV2-HPIQ3AG";
        addresses = ["dynamic"];
      };
    };

    selectedDevices = removeAttrs allDevices [host];
    sopsFile = flakeRoot + "/secrets/hosts/${host}.yaml";
    partners = builtins.attrNames selectedDevices;
  in {
    sops.secrets = {
      "syncthing/${host}/key" = {
        inherit sopsFile;
        key = "syncthing/key";
      };
      "syncthing/${host}/cert" = {
        inherit sopsFile;
        key = "syncthing/cert";
      };
    };

    services.syncthing = lib.mkDefault {
      enable = true;
      dataDir = "/home/${username}";
      user = username;
      key = "/run/secrets/syncthing/${host}/key";
      cert = "/run/secrets/syncthing/${host}/cert";
      settings = {
        gui = {
          user = username;
          password = "$2b$10$vLxAG0mJNZ//pQ4o.MaQlO5bZVqsDGZCM.wnsSdKdxy/ohd1upkBK";
        };
        devices = selectedDevices;
        folders = {
          "Alex's Shared Resources" = {
            id = "axar4-mmmgm";
            path = "/home/${username}/Documents/syncthing/asr";
            devices = partners;
          };
          "Family Photos" = {
            id = "nazam-5czbx";
            path = "/home/${username}/Documents/syncthing/fp";
            devices = partners;
          };
          "Whole House Sharing" = {
            id = "x4hhk-olcfd";
            path = "/home/${username}/Documents/syncthing/whs";
            devices = partners;
          };
          "Obsidian" = {
            id = "esuad-snwkk";
            path = "/home/${username}/Documents/syncthing/obsidian";
            devices = partners;
          };
        };
      };
    };
  };
}
