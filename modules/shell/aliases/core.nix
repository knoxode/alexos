# For every account, in both zsh and bash.
{
  flake.wrappers.zsh = {
    pkgs,
    lib,
    ...
  }: {
    zshAliases = {
      c = "clear";
      # Reboot straight into the firmware setup screen.
      bios = "systemctl reboot --firmware-setup";
      nhc = "nh clean all";
      ncg = "nix-collect-garbage --delete-old && sudo nix-collect-garbage -d && sudo /run/current-system/bin/switch-to-configuration boot";
      ls = "ls --color=auto";
      ll = "ls -la";
      lt = "ls -lat";
      cat = lib.getExe pkgs.bat;
      icat = "kitten icat";
      logout = "hyprctl dispatch 'hl.dsp.exit()'";
      man-nixos = "man configuration.nix";
      setup_nix_env = "echo 'use nix' > .envrc && direnv allow";
      arc-login = "ssh -X reub0524@arc-login.arc.ox.ac.uk || ssh -X reub0524@gateway.arc.ox.ac.uk 'ssh -X reub0524@arc-login.arc.ox.ac.uk'";
      arc-htc = "ssh -X reub0524@htc-login.arc.ox.ac.uk || ssh -X reub0524@gateway.arc.ox.ac.uk 'ssh -X reub0524@arc-login.arc.ox.ac.uk'";
      ag-login = "ssh ag";
      prox-login = "ssh prox";
      plex-login = "ssh plex";
    };
  };

  # The same for bash and an unwrapped zsh, plus what depends on the host.
  flake.modules.nixos.common = {
    config,
    host,
    ...
  }: {
    environment.shellAliases =
      config.wrappers.zsh.zshAliases
      // {
        # nh: switch/boot/test abort on evaluation failure; --update refreshes
        # flake.lock first.
        fr = "nh os switch --hostname ${host}";
        fu = "nh os switch --hostname ${host} --update";
        frb = "nh os boot --hostname ${host}";
        fub = "nh os boot --hostname ${host} --update";
        node-login = "ssh ${config.alexos.owner}@10.8.0.3";
        nomad-login = "ssh ${config.alexos.owner}@10.8.0.4";
        reuby-login = "ssh ${config.alexos.owner}@10.8.0.5";
      };
  };
}
