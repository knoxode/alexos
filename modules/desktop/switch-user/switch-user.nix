# "Switch user" on the lock screen. greetd shows one greeter or session on tty1, so a
# second greetd on tty7 takes the other person, started when the button is pressed. The
# button goes to whichever of the two terminals it is not on, which is enough for two
# people at a time. The greeter has the same button when someone is logged in on the other
# terminal, to go back to their lock screen.
let
  units = {
    "1" = "greetd.service";
    "7" = "switch-user.service"; # logind puts text logins on tty2 to tty6
  };

  switchUser = pkgs:
    pkgs.writeShellApplication {
      name = "switch-user";
      runtimeInputs = [pkgs.systemd pkgs.jq];
      text = ''
        if [ "$XDG_VTNR" = 1 ]; then
          unit=${units."7"} vt=7
        else
          unit=${units."1"} vt=1
        fi
        # For the greeter: is anyone logged in over there?
        if [ "''${1-}" = --check ]; then
          loginctl list-sessions --json=short |
            jq --exit-status "any(.[]; .tty == \"tty$vt\" and .class == \"user\")"
          exit
        fi
        systemctl start --no-ask-password "$unit"
        # Already running: greetd only changes terminal when it starts.
        busctl call org.freedesktop.login1 /org/freedesktop/login1/seat/seat0 \
          org.freedesktop.login1.Seat SwitchTo u "$vt"
      '';
    };
in {
  flake.wrappers.noctalia = {pkgs, ...}: {
    runtimePkgs = [(switchUser pkgs)];
  };

  flake.modules.nixos.desktop = {
    config,
    lib,
    pkgs,
    ...
  }: let
    greetd = config.services.greetd;
    greeter = config.services.displayManager.noctalia-greeter.package;

    # Logging in while already logged in on the other terminal would start a second
    # desktop for the same account. This goes back to the first one instead, unlocked,
    # since the password was just checked.
    returnToSession = pkgs.writeShellApplication {
      name = "return-to-session";
      runtimeInputs = [pkgs.systemd pkgs.jq];
      text = ''
        case "$PAM_TTY" in
          tty1) unit=${units."1"} other=tty7 ;;
          tty7) unit=${units."7"} other=tty1 ;;
          *) exit 0 ;;
        esac
        # Only a session found may refuse the login: any failure here lets it through.
        sessions=$(loginctl list-sessions --json=short | jq -r --arg user "$PAM_USER" --arg tty "$other" \
          '.[] | select(.user == $user and .tty == $tty and .class == "user") | .session') || exit 0
        for session in $sessions; do
          state=$(loginctl show-session "$session" --property=State --value) || continue
          # A session that has ended stays listed while a program from it still runs.
          if [ "$state" != closing ]; then
            loginctl activate "$session" || exit 0
            loginctl unlock-session "$session" || true
            # Or it would show a new greeter, and change terminal to do so.
            systemctl stop --no-block "$unit" || true
            exit 1
          fi
        done
      '';
    };
  in {
    # The greeter has no setting or plugin for a button of our own. If a release breaks
    # the patch, dropping it loses that button and nothing else.
    services.displayManager.noctalia-greeter.package = pkgs.noctalia-greeter.overrideAttrs (old: {
      patches = (old.patches or []) ++ [(pkgs.replaceVars ./greeter-button.patch {switchUser = lib.getExe (switchUser pkgs);})];
    });

    systemd.services.switch-user = {
      description = "Greeter for a second person";
      wants = ["systemd-user-sessions.service"];
      after = ["systemd-user-sessions.service"];
      restartIfChanged = false;
      serviceConfig =
        config.systemd.services.greetd.serviceConfig
        // {
          ExecStart = "${lib.getExe greetd.package} --config ${(pkgs.formats.toml {}).generate "greetd.toml" (lib.recursiveUpdate greetd.settings {
            terminal.vt = 7;
            # Without the --user of the first greeter, so it asks who is logging in.
            default_session.command = lib.getExe' greeter "noctalia-greeter-session";
          })}";
        };
    };

    security = {
      pam.services.greetd.rules.session.return-to-session = {
        order = 0;
        control = "requisite";
        modulePath = "${config.security.pam.package}/lib/security/pam_exec.so";
        args = ["type=open_session" (lib.getExe returnToSession)];
      };

      polkit.extraConfig = ''
        polkit.addRule(function(action, subject) {
          if (action.id == "org.freedesktop.systemd1.manage-units" &&
              action.lookup("verb") == "start" &&
              ${builtins.toJSON (lib.attrValues units)}.indexOf(action.lookup("unit")) >= 0 &&
              subject.local && subject.active) {
            return polkit.Result.YES;
          }
        });
      '';
    };
  };
}
