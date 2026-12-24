{pkgs}: let
  inherit (pkgs) writeShellApplication;

  common = with pkgs; [coreutils gnused gawk gnugrep findutils jq];

  # One script per file in ./bin, each shellchecked when it is built.
  script = name: file: extra:
    writeShellApplication {
      inherit name;
      runtimeInputs = common ++ extra;
      text = builtins.readFile file;
    };

  logs = script "aos-hypr-logs" ./bin/logs.sh [];
  debug = script "aos-hypr-debug" ./bin/debug.sh [];
  explain = script "aos-hypr-explain" ./bin/explain.sh [];
  ipc = script "aos-hypr-ipc" ./bin/ipc.sh [logs];
  status = script "aos-hypr-status" ./bin/status.sh [];
  monitor = script "aos-hypr-monitor" ./bin/monitor.sh [ipc];
  sun = script "aos-hypr-sun" ./bin/sun.sh [pkgs.curl];

  # Run by the user activation script in default.nix, not a command for people.
  activate = script "aos-hypr-activate" ./bin/activate.sh [];

  # `aos hypr <command>`. The commands are on its PATH, not on the user's.
  aos-hypr-script = script "aos-hypr" ./bin/aos-hypr.sh [logs debug explain ipc status monitor sun];

  # `aos` finds this function by name (_aos_<module>) when completing.
  completion = pkgs.runCommand "aos-hypr-completion" {} ''
    install -Dm644 ${./completions/_aos_hypr} $out/share/zsh/site-functions/_aos_hypr
  '';

  aos-hypr = pkgs.symlinkJoin {
    name = "aos-hypr";
    paths = [aos-hypr-script completion];
  };

  relink = script "aos-hypr-dev-relink" ./bin/dev-relink.sh [];
  workspace-test = script "aos-hypr-dev-workspace-test" ./bin/dev-workspace-test.sh [];

  # `aos hypr dev ...`: only for users who work on the config.
  aos-hypr-dev = script "aos-hypr-dev" ./bin/dev.sh [relink workspace-test pkgs.git pkgs.lua5_4];
in {
  inherit activate aos-hypr aos-hypr-dev logs debug explain ipc status monitor sun;
}
