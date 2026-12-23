{
  flake.modules.nixos."sops" = {
    config,
    host,
    inputs,
    flakeRoot,
    pkgs,
    ...
  }: let
    hostFile = flakeRoot + "/secrets/hosts/${host}.yaml";

    # Names (and so /run/secrets paths) are unchanged; only the file and key differ.
    hostSecret = key: {
      sopsFile = hostFile;
      inherit key;
    };

    hostSecrets = {
      "syncthing/${host}/key" = hostSecret "syncthing/key";
      "syncthing/${host}/cert" = hostSecret "syncthing/cert";
      "wireguard/${host}/i6privatekey" = hostSecret "wireguard/i6privatekey";
    };

    commonSecrets = {
      "wireguard/presharedkey" = {};
      # Fine-grained PAT used for GitHub API calls from this machine (opening
      # PRs, enabling auto-merge). Consumed by reading /run/secrets/github/token
      # directly; not an environment variable.
      "github/token" = {
        owner = config.alexos.owner;
        mode = "0400";
      };
      "eduroam/password" = {};
    };
  in {
    imports = [
      inputs.sops-nix.nixosModules.sops
    ];

    environment.systemPackages = with pkgs; [
      sops
    ];

    sops = {
      defaultSopsFile = flakeRoot + /secrets/default.yaml;
      defaultSopsFormat = "yaml";
      age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
      secrets = commonSecrets // hostSecrets;
    };
  };
}
