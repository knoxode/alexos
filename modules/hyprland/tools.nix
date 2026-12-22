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

  # `aos hypr <command>`. The commands are on its PATH, not on the user's.
  aos-hypr = script "aos-hypr" ./bin/aos-hypr.sh [logs debug explain];

  relink = script "aos-hypr-dev-relink" ./bin/dev-relink.sh [];
  workspace-test = script "aos-hypr-dev-workspace-test" ./bin/dev-workspace-test.sh [];

  # `aos hypr dev ...`: only for users who work on the config.
  aos-hypr-dev = script "aos-hypr-dev" ./bin/dev.sh [relink workspace-test pkgs.git pkgs.lua5_4];
in {
  inherit aos-hypr aos-hypr-dev logs debug explain;
}
