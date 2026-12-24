{
  flake.modules.nixos.common = {
    config,
    inputs,
    flakeRoot,
    pkgs,
    ...
  }: {
    imports = [inputs.sops-nix.nixosModules.sops];

    environment.systemPackages = [pkgs.sops];

    # A secret is declared in the file of the feature that uses it.
    sops = {
      defaultSopsFile = flakeRoot + /secrets/default.yaml;
      age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];
      # Fine-grained PAT used for GitHub API calls from this machine (opening
      # PRs, enabling auto-merge). Consumed by reading /run/secrets/github/token
      # directly; not an environment variable.
      secrets."github/token" = {
        owner = config.alexos.owner;
        mode = "0400";
      };
    };
  };
}
