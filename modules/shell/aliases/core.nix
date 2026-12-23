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

      #Git related aliases
      ggpur = "ggu";
      g = "git";
      gs = "git status";
      ga = "git add";
      gaa = "git add --all";
      gapa = "git add --patch";
      gau = "git add --update";
      gav = "git add --verbose";
      gwip = "git add -A; git rm $(git ls-files --deleted) 2> /dev/null; git commit --no-verify --no-gpg-sign --message ${"--wip-- [skip ci]"}";
      gam = "git am";
      gama = "git am --abort";
      gamc = "git am --continue";
      gamscp = "git am --show-current-patch";
      gams = "git am --skip";
      gap = "git apply";
      gapt = "git apply --3way";
      gbs = "git bisect";
      gbsb = "git bisect bad";
      gbsg = "git bisect good";
      gbsn = "git bisect new";
      gbso = "git bisect old";
      gbsr = "git bisect reset";
      gbss = "git bisect start";
      gbl = "git blame -w";
      gb = "git branch";
      gba = "git branch --all";
      gbd = "git branch --delete";
      gbD = "git branch --delete --force";
      gbm = "git branch --move";
      gbnm = "git branch --no-merged";
      gbr = "git branch --remote";
      ggsup = "git branch --set-upstream-to=origin/$(git_current_branch)";
      gbg = "LANG=C git branch -vv | grep ${": gone\]"}";
      gco = "git checkout";
      gcom = "git commit -m";
      gcoa = "git commit -a -m";
      gcor = "git checkout --recurse-submodules";
      gcb = "git checkout -b";
      gcB = "git checkout -B";
      gcd = "git checkout $(git_develop_branch)";
      gcm = "git checkout $(git_main_branch)";
      gcp = "git cherry-pick";
      gcpa = "git cherry-pick --abort";
      gcpc = "git cherry-pick --continue";
      gclean = "git clean --interactive -d";
      gcl = "git clone --recurse-submodules";
      gclf = "git clone --recursive --shallow-submodules --filter=blob:none --also-filter-submodules";
    };
  };

  # The same for bash and an unwrapped zsh, plus what depends on the host.
  flake.modules.nixos.shell-aliases = {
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
