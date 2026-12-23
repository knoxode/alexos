#!/usr/bin/env zsh
# Tests for the zsh completions of `aos` and `aos hypr`, in a real interactive
# zsh driven through a pseudo-terminal: type, press Tab, press Enter, and look
# at the arguments a stub `aos` received.
#
#   zsh modules/hyprland/tests/completion_test.zsh <aos pkg>
#
# tools_test.sh runs this with the package it built. Only the aos package's
# own completion directory is put on fpath, as on an installed system: the
# module's `_aos_hypr` must come with it.
emulate -L zsh
zmodload zsh/zpty || { print "zsh/zpty is not available"; exit 1 }

aos_pkg=$1
[[ -r $aos_pkg/share/zsh/site-functions/_aos ]] \
  || { print "usage: completion_test.zsh <aos pkg>"; exit 1 }
[[ -r $aos_pkg/share/zsh/site-functions/_aos_hypr ]] \
  || { print "FAIL the aos package does not carry the hypr completion (_aos_hypr)"; exit 1 }

work=$(mktemp -d)
trap 'rm -rf $work' EXIT
mkdir -p $work/state/hypr $work/bin $work/mbin

# Fixture: a log with some operations, a debug file with one rule.
print -r -- '{"ts":"2026-12-21T10:00:00","level":"debug","path":"events.monitorChange>display.configure","msg":"plan"}' >$work/state/hypr/alexos.jsonl
print -r -- '{"ts":"2026-12-21T10:00:01","level":"debug","path":"events.monitorChange>workspaces.layout>workspaces.apply","msg":"plan"}' >>$work/state/hypr/alexos.jsonl
print -r -- 'workspaces.apply debug' >$work/state/hypr/debug
# A hyprctl that knows two monitors, for completing their names and modes.
print -r -- '#!/bin/sh' >$work/mbin/hyprctl
print -r -- "echo '[{\"name\":\"eDP-1\",\"availableModes\":[\"1920x1080@143.99900Hz\",\"1920x1080@59.99500Hz\"]},{\"name\":\"DP-1\",\"availableModes\":[\"2560x1440@59.95000Hz\"]}]'" >>$work/mbin/hyprctl
chmod +x $work/mbin/hyprctl
print -r -- '{"automation.pause":{"description":"Stop it","args":[{"name":"what","choices":["brightness","power","all"]},{"name":"duration","optional":true}]},"monitors.refresh":{"description":"Plan again now","args":[]},"ping":{"description":"Pong","args":[]},"power.source":{"description":"The power source changed","args":[{"name":"source","choices":["ac","battery"]}]}}' >$work/state/hypr/ipc.json

typeset -i passed=0 failed=0

# read_until MARKER: collect output until it appears (or 4 seconds pass).
read_until() {
  local marker=$1 chunk
  reply=""
  local -i i
  for i in {1..40}; do
    chunk=""
    zpty -r -t z chunk 2>/dev/null && reply+=$chunk || sleep 0.1
    [[ $reply == *$marker* ]] && return 0
  done
  return 1
}

start_shell() {
  # $1: a directory to put first on PATH (holds a stub aos-hypr-dev, or is empty)
  rm -f $work/args
  # The shell's PATH leaves out any directory that holds a real aos-hypr-dev,
  # so the "not installed" cases do not depend on what this machine has
  # installed. zsh is started by absolute path, as it may live in such a directory.
  local zsh_bin=$(whence -p zsh) dir
  local -a keep
  for dir in $path; do
    [[ -x $dir/aos-hypr-dev ]] || keep+=$dir
  done
  zpty z env XDG_STATE_HOME=$work/state PATH="$1:${(j.:.)keep}" $zsh_bin -f -i
  zpty -w z "stty cols 400; PS1='> '; setopt nolistbeep; LISTMAX=1000; fpath=($aos_pkg/share/zsh/site-functions \$fpath); autoload -Uz compinit; compinit -u -d $work/zcompdump; aos() { print -rl -- \"\$@\" > $work/args }; print SETUP-\$((1+1))"
  read_until "SETUP-2" || { print "shell did not start"; return 1 }
}

stop_shell() {
  zpty -d z 2>/dev/null
}

# settle: wait until the terminal has been quiet for 0.6 seconds (max 6).
settle() {
  local chunk
  local -i quiet=0 total=0
  while (( quiet < 6 && total < 60 )); do
    chunk=""
    if zpty -r -t z chunk 2>/dev/null; then
      quiet=0
    else
      quiet+=1
      sleep 0.1
    fi
    total+=1
  done
}

# complete LINE EXPECTED-ARGS NAME [PATHDIR]: Tab once, Enter, compare the arguments.
complete() {
  local line=$1 want=$2 name=$3 extra=${4:-}
  start_shell "$extra" || { failed+=1; print "FAIL $name: no shell"; return }
  zpty -w -n z "$line"$'\t'
  # Let the completion finish before Enter: the first Tab loads the functions
  # and may run jq. Output stops arriving when the line has been redrawn.
  settle
  zpty -w -n z $'\r'
  local -i i
  for i in {1..40}; do
    [[ -s $work/args ]] && break
    sleep 0.1
  done
  if [[ -s $work/args ]]; then
    local -a got_args=("${(@f)$(<$work/args)}")
    local got=""
    local a
    for a in $got_args; do got+="[$a]"; done
    if [[ $got == $want ]]; then
      passed+=1
    else
      failed+=1
      print "FAIL $name\n     typed [$line<Tab>] expected $want, got $got"
    fi
  else
    failed+=1
    print "FAIL $name\n     typed [$line<Tab>]: nothing ran (completion left the line unrunnable)"
  fi
  stop_shell
}

# lists LINE NAME WANTED... : Tab Tab, then every WANTED must be among the candidates.
lists() {
  local line=$1 name=$2 extra=$3; shift 3
  start_shell "$extra" || { failed+=1; print "FAIL $name: no shell"; return }
  zpty -w -n z "$line"$'\t\t'
  sleep 0.8
  read_until "@@never@@" >/dev/null
  local out=$reply w missing=()
  for w in "$@"; do
    [[ $out == *$w* ]] || missing+=($w)
  done
  if (( $#missing == 0 )); then
    passed+=1
  else
    failed+=1
    print "FAIL $name\n     typed [$line<Tab><Tab>], not offered: $missing"
  fi
  stop_shell
}

not_offered() {
  local line=$1 name=$2 extra=$3 unwanted=$4
  start_shell "$extra" || { failed+=1; print "FAIL $name: no shell"; return }
  zpty -w -n z "$line"$'\t\t'
  sleep 0.8
  read_until "@@never@@" >/dev/null
  # the typed line itself never contains the word, so any hit is a candidate
  if [[ $reply == *$unwanted* ]]; then
    failed+=1
    print "FAIL $name\n     typed [$line<Tab><Tab>], but offered: $unwanted"
  else
    passed+=1
  fi
  stop_shell
}

complete 'aos h'                                   '[hypr]'                                   "aos completes a module"
complete 'aos hypr sta'                             '[hypr][status]'                            "aos hypr completes status"
complete 'aos hypr status --co'                    '[hypr][status][--color]'                   "status completes its option"
complete 'aos hypr l'                              '[hypr][logs]'                              "aos hypr completes a command"
complete 'aos hypr de'                             '[hypr][debug]'                             "dev is not offered where it is not installed"
complete 'aos hypr logs --le'                      '[hypr][logs][--level]'                     "logs completes an option"
complete 'aos hypr logs --level w'                 '[hypr][logs][--level][warn]'               "logs completes a level"
complete 'aos hypr logs --since-' '[hypr][logs][--since-last]' "logs completes --since-last"
complete 'aos hypr sun f'                            '[hypr][sun][fetch]'                        "sun completes its commands"
complete 'aos hypr sun fetch --f'                   '[hypr][sun][fetch][--force]'               "sun fetch completes --force"
complete 'aos hypr logs -p disp'                   '[hypr][logs][-p][display.configure]'       "logs --path completes operation names from the log"
complete 'aos hypr logs -p workspaces.l'           '[hypr][logs][-p][workspaces.layout]'       "logs --path offers every segment, not only the last"
complete 'aos hypr logs -s 6'                      '[hypr][logs][-s][6h]'                      "logs --since suggests durations"
complete 'aos hypr logs -s 1'                      '[hypr][logs][-s][1]'                       "an ambiguous prefix (1h, 1d) is left alone, not guessed"
complete 'aos hypr explain disp'                   '[hypr][explain][display.configure]'        "explain completes operation names"
complete 'aos hypr i'                              '[hypr][ipc]'                               "aos hypr completes ipc"
complete 'aos hypr ipc c'                          '[hypr][ipc][call]'                         "ipc completes call"
complete 'aos hypr ipc call pow'                   '[hypr][ipc][call][power.source]'           "ipc call completes entry points from the registry"
complete 'aos hypr ipc call power.source b'        '[hypr][ipc][call][power.source][battery]'  "ipc call completes the argument's choices"
complete 'aos hypr ipc call automation.pause br'  '[hypr][ipc][call][automation.pause][brightness]' "ipc call completes a system to pause"
complete 'aos hypr ipc call automation.pause all 3' '[hypr][ipc][call][automation.pause][all][3]'  "the optional duration offers nothing to complete"
complete 'aos hypr mon'                            '[hypr][monitor]'                           "aos hypr completes monitor"
complete 'aos hypr monitor se'                     '[hypr][monitor][set]'                      "monitor completes set"
complete 'aos hypr monitor set D'                  '[hypr][monitor][set][DP-1]'                "monitor set completes a connected port"  "$work/mbin"
complete 'aos hypr monitor set DP-1 --pos'         '[hypr][monitor][set][DP-1][--position]'    "monitor set completes a flag"
complete 'aos hypr monitor set DP-1 --position right-of:e' '[hypr][monitor][set][DP-1][--position][right-of:eDP-1]' "monitor set completes a position against a connected monitor" "$work/mbin"
complete 'aos hypr monitor set DP-1 --mode 2560'   '[hypr][monitor][set][DP-1][--mode][2560x1440@59.95000]' "monitor set completes the modes that monitor lists" "$work/mbin"
complete 'aos hypr monitor set eDP-1 --mode 1920x1080@14' '[hypr][monitor][set][eDP-1][--mode][1920x1080@143.99900]' "and not another monitor's modes" "$work/mbin"
complete 'aos hypr monitor set DP-1 --scale 1.2'   '[hypr][monitor][set][DP-1][--scale][1.25]'   "monitor set completes a scale"
complete 'aos hypr monitor set DP-1 --rep'         '[hypr][monitor][set][DP-1][--replace]'     "monitor set completes --replace"
complete 'aos hypr monitor reset se'               '[hypr][monitor][reset][setup]'             "monitor reset completes setup"
complete 'aos hypr monitor reset D'                '[hypr][monitor][reset][DP-1]'              "monitor reset completes a port" "$work/mbin"
complete 'aos hypr monitor list --co'              '[hypr][monitor][list][--color]'            "monitor list completes --color"
complete 'aos hypr monitor ke'                      '[hypr][monitor][keep]'                     "monitor completes keep"
complete 'aos hypr monitor set DP-1 --conf'         '[hypr][monitor][set][DP-1][--confirm]'     "monitor set completes --confirm"
complete 'aos hypr monitor pending --j'             '[hypr][monitor][pending][--json]'          "monitor pending completes --json"
complete 'aos hypr ipc call -v pow'                '[hypr][ipc][call][-v][power.source]'       "ipc call -v then completes entry points"
complete 'aos hypr ipc call -v power.source b'     '[hypr][ipc][call][-v][power.source][battery]' "ipc call -v shifts the argument choices along"
complete 'aos hypr ipc call -'                     '[hypr][ipc][call][-v]'                     "ipc call offers -v"
complete 'aos hypr debug u'                        '[hypr][debug][unset]'                      "debug completes a command"
complete 'aos hypr debug unset work'               '[hypr][debug][unset][workspaces.apply]'    "debug unset completes the globs in the debug file"
complete 'aos hypr debug set workspaces.apply dr'  '[hypr][debug][set][workspaces.apply][dryrun]' "debug set completes the words after the glob"

lists 'aos hypr ' "aos hypr offers its commands"            "" status monitor sun logs debug explain ipc
not_offered 'aos hypr ' "aos hypr does not offer dev unless installed" "" "development tools"

# A stub aos-hypr-dev on PATH stands in for the installed dev package.
print -r -- '#!/bin/sh' >$work/bin/aos-hypr-dev; chmod +x $work/bin/aos-hypr-dev
lists 'aos hypr ' "aos hypr offers dev where it is installed" "$work/bin" status monitor logs debug explain dev
complete 'aos hypr dev rel'                        '[hypr][dev][relink]'                       "dev completes relink"  "$work/bin"
complete 'aos hypr dev relink st'                  '[hypr][dev][relink][status]'               "dev relink completes status"  "$work/bin"
complete 'aos hypr dev relink of'                  '[hypr][dev][relink][off]'                  "dev relink completes off"  "$work/bin"
complete 'aos hypr dev test h'                     '[hypr][dev][test][headless]'               "dev test completes suites"  "$work/bin"

print "$passed passed, $failed failed"
(( failed == 0 ))
