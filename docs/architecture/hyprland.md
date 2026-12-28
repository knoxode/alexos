# Hyprland Architecture

**Config format**: Lua (Hyprland 0.55+). Hyprland itself is installed by the
NixOS module (`programs.hyprland`); this module only places its configuration, in
`/etc/xdg/hypr/`. Neither Home Manager nor any other home directory tool is involved.

---

## The idea

An event handler never decides and acts in the same breath. Each event follows
one path:

```
Hyprland event ──► ctx (snapshot) ──► system.plan(ctx) ──► pipeline ──► system.apply(actions)
   events/          ctx.lua            pure functions        core/        thin, calls hl.*
```

- **`ctx`** copies everything a decision needs (monitors, power state, host
  policy) into plain tables once per event. Nothing is read from Hyprland after
  that, so a decision can be tested without Hyprland and logged as it was.
- **`plan`** is a pure function: `ctx` in, a list of action records out
  (`{ kind = "rule", workspace = "3", monitor = "DP-1" }`).
- **The pipeline** sits between plan and apply. It logs the plan, drops action
  kinds you excluded, skips state that is already applied, and can stop short
  of applying (dry run).
- **`apply`** does what the actions say and nothing else.

Per-host differences are data (the host policy), not branches in the code.

---

## Module layout

```
modules/hyprland/
  default.nix        Places the Lua, host.lua and devices.lua in /etc; checks the config;
                     registers `aos hypr`; the log-pruning timer
  options.nix        The alexos.hyprland options
  _tools.nix         Builds the bin/ scripts into packages
  bin/               The `aos hypr` commands, one script each (logs, debug,
                     explain, dev, and the two dev tools)
  completions/       zsh completion for `aos hypr` (_aos_hypr)
  tests/             Plain-Lua tests (run.sh runs them all) and tools_test.sh
  lua/
    hyprland.lua     Entry point: requires and policy-dependent setup only
    policy.lua       Host policy with defaults (reads the generated host.lua)
    ctx.lua          Pure snapshot of monitors, power and policy
    events/          Hyprland events and timers, as operations
    core/            ops (operations, log, debug filter), pipeline, json, state files, ipc, rules
    systems/         workspaces, display, brightness, power, appearance, autostart
                     (each: plan.lua pure, apply.lua thin, init.lua wiring)
    lib/             Edge code: power source (sysfs), sun times (network), automation switches and saved monitor arrangements (state files)
    rules/           Window rules: compose, tags, apps, dialogs, system, layers
    settings/        Static hl.config: animations appearance env gpu layouts misc
                     permissions (not loaded: all commented out) render
    binds.lua        shared.lua  special_terminal.lua  workspace_rules.lua
```

---

## Deployment and live editing

| Where | What |
|-------|------|
| `/etc/xdg/hypr` | The Lua tree. Hyprland falls back to it when a user has no `~/.config/hypr/hyprland.lua` |
| `/etc/alexos/hypr/host.lua` | From `alexos.hyprland` in `modules/hosts/<host>/default.nix`: hostname, coordinates, host policy, autostart |
| `/etc/alexos/hypr/devices.lua` | The same: keyboard layout per device |

`hyprland.lua` adds `/etc/alexos/hypr` to `package.path`, so the host data is found
wherever the tree itself is loaded from.

**At build time** the whole config is loaded with this host's data by the Hyprland
this host runs (`system.checks`): a config that does not load fails the build.

**At a switch** `bin/activate.sh` runs for each logged-in user (and at login). It
reloads a running session if the config changed, because Hyprland gets no file
event when the `/etc` links are swapped.

**Live editing**: `aos hypr dev relink on [LUA_DIR]` makes `~/.config/hypr` a link
to the checkout's Lua (any worktree). Saving a file reloads Hyprland, and a new
file needs no rebuild. `aos hypr dev relink off` goes back.

- The link lasts through rebuilds and reboots, and a NixOS rollback does not roll
  back the Lua behind it. `aos hypr status` shows where the config comes from.
- The host data still comes from the running system: rebuild to change it.
- `on` refuses if `~/.config/hypr` has files of its own (`xdph.conf`, say).
- After changing which file is used by hand, run `hyprctl reload full-reset`. A
  plain `reload` keeps the path found at start.

---

## Host policy

`alexos.hyprland.policy` in `modules/hosts/<host>/default.nix`:

| Option | Meaning |
|--------|---------|
| `primary` | With two monitors, workspaces 1-5 go on the primary, 6-10 on the other. `"internal"` keeps 1-5 on `eDP-1`; `"external"` (default) moves them to the other monitor |
| `primaryDesc` | Description prefix of a fixed primary monitor; wins over `primary` |
| `repairStale` | Put a monitor that comes up on an empty out-of-range workspace back on its own range |
| `dynamicMonitors` | Choose modes and positions from the monitors present |
| `automaticBrightness` | Follow AC/battery and the sun |
| `brightnessCommand` | The command that sets the brightness; `{percent}` is replaced by the number. Default `noctalia msg brightness-set '*' {percent}`. Change this, not the Lua, if the tool changes; it must contain `{percent}` |
| `monitorRules` | Declarative `hl.monitor()` rules, applied while the config loads |

`alexos.hyprland.autostart` is a set of named entries (`enable`, `command`,
`workspace`, `prefix`, `suffix`, `order`). The final command is
`prefix command suffix`. Defaults live in `modules/hyprland/default.nix`; a host
adds, changes or switches one off:

```nix
autostart.spotify.enable = false;
autostart.signal = { command = "signal-desktop"; prefix = "uwsm app --"; order = 30; };
```

The options are serialised into `host.lua` by `lib.generators.toLua`, and
`policy.lua` fills in defaults for anything missing.

Three more options are not sent to Lua:

| Option | Meaning |
|--------|---------|
| `tools.enable` | Install `aos hypr` (default on) |
| `tools.dev.users` | Users who also get `aos hypr dev` (default none) |
| `log.retentionDays` | Days of daily log archives to keep (default 7) |

---

## Systems

| System | Plans | Pipeline |
|--------|-------|----------|
| `workspaces` | `rule` and `bind` (layout), `focus` (repair, restore) | rules and binds are state: identical ones are skipped; focus always runs |
| `display` | `monitor` (mode, position, scale per monitor) | the plan leaves out a monitor already in that mode, scale and place (compared with the live monitor, not the last apply). Saved arrangements (below) give the mode, scale and explicit positions |
| `brightness` | `brightness` (percent from the sun curve, and the command to set it) | remembered for 60 s: the same percent and command inside that minute is skipped, after it the value is sent again (the 30-minute refresh) |
| `power` | `powerprofile` | applied every time (unless paused) |
| `appearance` | `decoration` (blur/shadow profile: laptops never blur, and drop shadows on battery) | the same profile is skipped |
| `autostart` | `shell` and `launch` | once per session |

Brightness and power can each be **paused** (see "Pausing the automation"
below). A paused system plans nothing.

Only machines with a battery get power profiles: `ctx.has_battery` is false
where no power state is reported, and startup leaves `power` out. A power-source
change composes two operations, `events.powerSourceChanged` (appearance,
layout, display, brightness) and `events.powerProfile`, so a monitor change and
a battery change never touch each other.

### Hotplug

Hyprland can report a monitor change before `hl.get_monitors()` agrees, in
either direction. So the layout is planned again at 200 ms and 1500 ms after
every monitor change (a replan of an unchanged layout applies nothing), and a
monitor reported removed stays out of every snapshot until a `monitor.added`
for the same name clears it.

---

## Diagnostics

### Operations

Every function worth naming is an operation, made with `ops.op(name, fn)`. It
registers the name, catches errors (logged once, with one notification, at the
outermost operation), and gives every log call inside it a path such as
`events.monitorChange>workspaces.layout>workspaces.apply`.

### The debug file

`~/.local/state/hypr/debug` is ephemeral state, never declared in Nix. It is
read at each event, so edits apply on the next one. One rule per line: a glob,
then words. `#` starts a comment. A deeper rule overrides a shallower one.

```
workspaces.*       debug                 # log more (off error warn info debug trace)
brightness.*       off                   # log less
workspaces.apply   dryrun                # plan and log, never apply
events.monitorChange live                # cancel a dryrun set higher up
workspaces.apply   skip=bind,focus       # drop these action kinds before apply
```

A rule on an operation applies to everything beneath it. Errors always log.

### The log

`~/.local/state/hypr/alexos.jsonl`, one JSON object per line (`ts`, `level`,
`path`, `msg`, `data`). Read it with `aos hypr logs` (below), or with `jq`.
Records carry nested `data` (the plan, the context), so state over time is in
the log. Notifications are for errors only.

**Retention.** The first record written on a new day renames the previous
file to `alexos-YYYY-MM-DD.jsonl` (a rename, so nothing runs in the
compositor). A user timer, `hypr-log-prune.timer`, runs daily and deletes
archives older than `alexos.hyprland.log.retentionDays` (default 7). There is
no size cap: a debug level left on for a whole day is not limited.

### The `aos hypr` commands

`aos` is the alexos command (`modules/base/aos.nix`). A module registers
itself with `alexos.aos.commands.<name>`, and `aos <name> ...` runs it, so the
Hyprland module's commands are `aos hypr <command>`:

| Command | Does |
|---------|------|
| `aos hypr monitor ...` | Saved monitor arrangements: `list [--json]` what is connected and what is saved, `set NAME --position right-of:eDP-1 --mode ... --scale ... --rank N [--confirm SECONDS]`, `keep` / `revert` / `pending` for a change on trial, `save` the layout as it is now, `reset setup\|NAME`. See "Saved monitor arrangements" and "Monitor layout panel" |
| `aos hypr status` | One screen: is the config healthy now? Checks that Hyprland answers (with a time limit, so a frozen compositor shows as a failure), config errors, when the config last loaded, where it is loaded from (the system or a checkout; a file that hides the system config is a warning), leftover debug rules (a dry run is a warning), the log and its prune timer, the power source and profile, the last brightness, and the monitors. Read-only; exits 1 only if something is `FAIL` |
| `aos hypr sun` | Today's sunrise and sunset (`show`, the default), or look them up now (`fetch [--force]`). The config starts `fetch` itself in the background; see "Time limits" |
| `aos hypr logs` | Read or follow the log, across the daily archives: `-f` follow, `-p 'workspaces.*'` by operation, `-l warn` by level, `-s 30m` by age, `--since-last` only what you have not seen (see below), `-n 20` last N, `-v` verbose (full path and data), `-r` raw JSON, `--width N` |

By default `logs` prints a summary: the last two steps of the call path (a leading `…>` marks the rest), `applied 0 of 20, 20 unchanged` for an apply, `plan  10 rule, 10 bind` for a plan, and coloured JSON for any other data. Lines are cut to the terminal width with a `…` (only on a terminal; `--width 0` turns it off). `-v` gives the full path and every field, and `-r` the JSON lines for `jq`.
| `aos hypr debug` | Edit the debug file safely: `set GLOB WORDS`, `unset GLOB`, `list`, `clear`. Words are checked before they are written |
| `aos hypr explain OP` | The last plan an operation made and what happened to it (needs debug level on for it) |
| `aos hypr ipc call [-v] NAME [ARG...]` | Call a named entry point in the running config (see below). Silent on success; `-v` prints `ok` and the log records the call produced. `ipc list` shows what is registered |
| `aos hypr dev ...` | `relink on/off/status` and `test lua`/`test headless`; only for `tools.dev.users` |

Each is one script in `bin/`, built by `_tools.nix` with `writeShellApplication`
(so shellcheck runs at build time, and `jq` is pinned, not assumed).

**Completion (zsh).** `aos` ships `_aos`, generated from the registry: it
completes the module names, then hands the rest of the line to the module's own
`_aos_<module>` function, found on `fpath` (the Hyprland package ships
`_aos_hypr`). A module that registers with `aos` adds a completion by shipping
that one file. The Hyprland one completes commands, options and levels, and
reads your data: operation names come from the log, `debug unset` offers the
globs in your debug file, and `dev` is offered only where it is installed. These
land on `fpath` through the system profile (`/run/current-system/sw/share/zsh`),
so they are live after a switch; inside a `nix shell` add the package's
`share/zsh/site-functions` to `fpath` and run `compinit`. The debug
file it writes is the one the config reads: the test round-trips it through the
config's own parser.

### IPC: calling into the running config

Other programs (Noctalia's hooks, scripts, keybinds) reach the config through
named entry points, registered in Lua with `ipc.register` (`core/ipc.lua`):

```lua
ipc.register("power.source", {
  description = "The power source changed",
  args = { { name = "source", choices = { "ac", "battery" } } },
  run = function(source) power_change(source == "ac") end,
})
```

and called from outside as `aos hypr ipc call power.source battery`. That
runs `hyprctl eval "AosIpc('power.source','battery')"`: `AosIpc` is the only
global, and it looks the name up. Why this beats calling Lua globals directly:

- An unknown name or a wrong argument is rejected with a message that lists
  what is valid (and `hyprctl` exits non-zero), before any handler runs.
- Every call is an operation named `ipc.<name>`, so it is logged with its
  arguments and whatever it triggers nests beneath it
  (`ipc.power.source>events.powerChange>...`), and the debug file can select it.
- The caller checks the name and arguments first (plain characters only), so
  nothing can break out of the quoting.

`hyprctl eval` answers only `ok` or `error: <message>`; return values and
`print` output do not come back. So the list of entry points is written to
`~/.local/state/hypr/ipc.json` when the config loads, and `aos hypr ipc list` and
the Tab completion read it. A handler that fails inside is reported once, with
a notification, like any other operation; it does not reach the caller.

Registered now: `ping` (logs a pong; checks the way in), `power.source <ac|battery>`,
`monitors.refresh`, and `automation.pause` / `automation.resume` (below).
Noctalia's battery hooks call `power.source`. An argument can be optional (the
last ones only), and a spec can have a `validate` function: a bad value is then
refused to the caller before anything runs, instead of being logged inside. The old
`OnBatteryHook()`/`OnACHook()` globals are kept as thin callers of the same entry
point for hook configs not yet switched over; delete them (and their two lines
in `modules/editor/nvf/vim/languages.nix`) once the rebuilt Noctalia config is
live.

### Pausing the automation

Brightness (following the sun and the power source) and power profiles (following
the power source) sometimes need to be left alone: a presentation, a dark room at
noon, a benchmark. Each can be paused, so a Noctalia button can toggle it.

```
aos hypr ipc call automation.pause <brightness|power|all> [DURATION]
aos hypr ipc call automation.resume <brightness|power|all>
```

`DURATION` is `30m`, `2h`, `1d` and so on, at most `7d`; leave it out to pause
until resumed. While paused the system plans and sets nothing, so what was last
set stays, including anything you changed by hand. On resume, or when the time
runs out, the system is applied again straight away, and what the pipeline
remembered as sent is forgotten first, so a value that happens to match the last
one is still sent.

The switches are kept in `~/.local/state/hypr/automation.json`, so a pause
survives a config reload and a reboot (a timed one that ran out while the
config was not running is dropped on the next load):

```json
{"brightness": {"paused": false},
 "power": {"paused": true, "since": 1797950000, "until": 1797957200}}
```

`until` is missing for a pause with no end. The file is for reading, which is
what a button does; change it through the entry points, because they also log,
set the timer and apply the system again. A file that is broken or the wrong
shape is ignored whole and said so in the log (it can never keep the config from
loading). `aos hypr status` shows a pause, and warns about one with no end.

The file is written with `core/state`, the small helper for state files:
strict `core/json` decoding, and a write that replaces the file in one rename.

### Saved monitor arrangements

Where a monitor sits, its mode and scale, and which workspaces it owns can be
saved, and are then used whenever those monitors are connected. With nothing
saved the config places monitors exactly as it always did: one or two of them,
the internal panel first, the rest `auto-right`.

Two kinds of preference are kept apart, in `~/.local/state/hypr/monitors.json`:

| Kind | Belongs to | Holds |
|------|------------|-------|
| `monitors[description]` | the screen, wherever it is plugged in | `mode` (`2560x1440@60`), `scale` |
| `setups[]` | one combination of monitors connected together | `members`, `layout[description]` = `position`, `rank`; `primary` |

A monitor is known by its description (make, model, often a serial), not its
port, because `DP-1` and `DP-2` can swap. One that reports no description (a
virtual output such as a headless one) is known by `port:NAME`, the only name it
has; `ctx` calls this the monitor's `key`. A position is `right-of:DESC`, `left-of:`, `above:`, `below:` (edges
touching, tops or left sides aligned) or `X,Y`. Two monitors that cannot be told
apart by description (identical screens with no serial) disable saved
arrangements, with a warning, rather than guess.

Position and rank are per **setup** because they only mean something among the
monitors present at once. Two saved setups can claim the same slot without
either being wrong, so a conflict can only arise inside one setup, and it is
caught when that setup is edited, on the resolved rectangles (a monitor's size is
its mode divided by its scale). One check covers two monitors on the same side,
overlaps after a scale change, cycles and references to a monitor that is not
connected.

**Which setup is used.** The one saved for exactly the monitors connected; else
the largest saved setup whose monitors are all connected (the *base*), with the
others placed to the right of everything placed so far, in order. A combination
with no saved setup is mentioned once per session with a notification, but only
to someone who has saved a setup at all.

**Editing.**

```
aos hypr monitor set DP-1 --position right-of:eDP-1
aos hypr monitor set DP-1 --mode 2560x1440@144 --scale 1.25
aos hypr monitor save          # the layout as it is now
aos hypr monitor reset setup   # forget this combination's arrangement
aos hypr monitor reset DP-1    # forget DP-1's saved mode and scale
```

The command line takes port names and `monitors.set` / `monitors.save` /
`monitors.reset` entry points do the work (`systems/display/edit.lua`), so the
same path serves a script, a keybind or a panel. `save` stores monitors exactly
beside another relative to it, and anything else as coordinates.

If the position asked for is taken, nothing changes and the conflict comes back
naming both monitors and the ways out. In a terminal `set` asks; elsewhere it
fails and the options are flags:

- `--replace`: the new monitor takes the place, the one that was there moves to
  the far right
- `--insert`: the new monitor takes the place, the one that was there moves
  beside it on the same side (offered only when it was in the same slot)
- or choose another place

A bad value (a mode the monitor does not list, a scale of 0, a monitor that is
not connected) is refused in words before anything is saved or sent. A mode or
position that cannot be used when the monitors are next planned (it was valid
when saved) falls back to the automatic one with a warning, never to a dead
screen.

On battery the 60 Hz cap holds for a saved mode too: the monitor keeps the saved
size and scale, and gets its saved refresh rate back on AC. If that size has no
mode within the cap, the automatic one is used, and a monitor with nothing
within the cap keeps its saved mode.

The file is read when the config loads, strictly: anything wrong refuses the
whole file with a reason in the log, and the usual placement is used. It is
written through `core/state` on every change.

### Workspaces across monitors

One monitor holds workspaces 1-10. With two or more, monitors are put in rank
order and monitor k holds the block 5(k-1)+1 to 5k: 1-5, 6-10, 11-15, and so on.

**Switching.** `SUPER + 1` to `SUPER + 5` switch every monitor to its own Nth
workspace at once, and focus stays on the monitor you were on (the bind is a Lua
function: it focuses each block, then focuses your starting monitor again). Keys
6-0 are unbound while there are two or more monitors.

**Moving a window.** Up to two monitors, `SUPER + SHIFT + N` sends the window to
workspace N (1-10), as before. With three or more, those keys are taken by chords:
`SUPER + SHIFT + <monitor rank>` opens a submap in which `1`-`5` send the window to
that monitor's workspace 1-5 and close the submap; `Escape` leaves without moving.
Ranks above 9 get no chord.

**Rank order.** A saved rank (`aos hypr monitor set NAME --rank N`) decides.
Monitors without one come after the ranked ones, the policy's primary first, then
left to right by position. Stale-workspace repair checks each monitor against its
own block.

The binds are one set (`kind = "bind"`, with a `mode` of `focus`, `switch`, `move`
or `chord`), replaced together whenever the monitors change, so nothing is left
behind when a monitor goes away. `aos hypr dev test headless` checks one, two and
three monitors on headless outputs.

Not proved live: a real key press reaching the Lua function bind. The test runs the
same function by hand and checks that the bind is registered, because no key
injection worked in this session.

### Seeing only what is new

`aos hypr logs --since-last` shows the records newer than a marker
(`~/.local/state/hypr/logs-seen`, the timestamp of the newest record at the last
look) and then moves the marker. `aos hypr status` counts the errors and
warnings newer than the same marker, so looking at them clears the warning.
Status only reads the marker. With no marker yet both use the last hour.

The marker moves only when the run showed everything that matters: not with
`--path` or `--last`, and not with `--level error` (the warnings would be marked
seen unseen). A run that showed part says so on stderr and leaves it. A record
must be strictly newer than the marker, so two records in the same second as a
look may be missed; the log's own clock is used, never the time now.

### Monitor layout panel

`noctalia-plugins/hypr-layout/` is a Noctalia plugin (Luau): a panel that draws
the monitors from `aos hypr monitor list --json` and applies changes with
`aos hypr monitor set`. It holds no rules of its own. Whether a place is free,
which workspaces a monitor owns and what gets saved are decided by the command
and the Lua config, so the panel and the command line cannot disagree.

- **Open it** with `SUPER + M` (`noctalia msg panel-toggle alexos/hypr-layout:layout`).
- **Installed** declaratively: `modules/desktop/noctalia/settings.nix` has a `path`
  plugin source (`alexos`, the plugins directory as copied into the store, which
  Noctalia treats as read-only) and `alexos/hypr-layout` in `plugins.enabled`. A
  rebuild installs it; nothing is clicked.
- **Developing it:** the store copy cannot be edited, so for a live loop add the
  checkout as another source by hand
  (`noctalia msg plugins source add dev path <checkout>/modules/hyprland/noctalia-plugins`),
  take `alexos/hypr-layout` out of `plugins.enabled` meanwhile (the id would clash
  between the two sources) and edits to `.luau` files hot-reload. Agent shells
  need `WAYLAND_DISPLAY=wayland-1` for `noctalia msg`.

- **Map and drag.** Each monitor is a rectangle (its logical size: pixels
  divided by scale), with a drag handle in the middle and a drop zone on each
  edge. Dropping on the right edge of DP-1 is `--position right-of:DP-1`. A taken
  place is refused by the command (`conflict:`); the panel offers Replace and
  Insert. Drops carry no coordinates, only the zone's value, so there is no free
  pixel placement (`X,Y` stays in the command line).
- **Cards.** Mode, scale, rank ("workspaces") and a "move to" choice for people
  who do not drag. A rank is "auto" until saved, because the effective order
  depends on the policy's primary monitor, which the panel cannot see.
- **Blocked modes.** On battery the panel announces that modes above 60 Hz are
  blocked and marks them `(blocked)`. They can still be picked: the choice is
  saved and used on AC. The limit is the config's (`systems/display/plan.lua`),
  published per output in `~/.local/state/hypr/monitor-limits.json` whenever it
  plans the monitors, and passed on as `refresh_limit` by `list --json`. The open
  panel checks that file each second, so the notice follows the power source.
- **Changes on trial.** `set ... --confirm N` applies a change, remembers the
  saved state from before it, and schedules `aos hypr monitor revert` with a
  transient systemd timer, one unit per change (`aos-hypr-monitor-revert-<id>`,
  recorded in `monitor-pending.json`). `keep` cancels it. The timer is not the
  panel's: it fires with the panel closed, or with a screen that went black.
  Two systemd details matter: the timer sets `AccuracySec=1s` (the default lets
  a timer fire up to a minute late, so "10 seconds" took 16 to 30), and each
  change has its own unit name (a fixed name is refused while the last undo's
  service still exists). If no timer can be scheduled the change is undone at
  once, since a change with no undo is never left applied. A second change while one waits keeps the first change's starting
  point, so the undo goes back to the last confirmed state. Mode, scale and
  position are applied on trial; a rank is not. `status` warns while one waits.
  Undoing restores `monitors.json` and reloads the config, which applies each
  monitor once.
- **Tests.** The panel's decisions (geometry, option lists, the command line) are
  in `lib/layout.luau`, with no Noctalia in it, so `luau` runs them
  (`tests/noctalia_layout_test.luau`, part of `tests/run.sh`, checked with
  `luau-analyze --!strict`). The panel file is thin glue and is checked live.
- **Testing live** without a second monitor: `hyprctl output create headless`;
  `noctalia msg plugin alexos/hypr-layout:layout all drop 'NAME|right-of:eDP-1'`
  takes the same path as a drag.
- **Colours** are palette roles (`primary`, `secondary`, `tertiary` with
  `_container` fills), so the panel follows the theme. The battery notice is
  the exception: always amber, to stand out. `ui.select` counts from 0.

### Time limits

Hyprland runs each Lua entry point against a wall-clock budget: 50 ms for an
event callback or a timer, 100 ms for a key bind, 250 ms for `hyprctl eval`,
1500 ms for the whole config load. The watchdog counts VM instructions (every
10 000) and compares them with the deadline, so it cannot fire while Lua is
blocked in a C call; it fires at the first Lua after the deadline has passed.
The line in a "timed out" error therefore names where Lua happened to be, not
what was slow.

Two rules follow. **Nothing that waits belongs in Lua**: no `io.popen`, no
`os.execute`, no network. Slow work is a separate process started with
`hl.exec_cmd`, which returns at once, and it hands back its answer in a file the
Lua only reads. The sunrise lookup is the example: `lib/sun.lua` reads
`sun.json`, and when there is nothing for today starts
`aos hypr sun fetch` (at most once an hour). That lookup used to be a blocking
`curl` that waited 3 s on a network where IPv6 hangs, inside the callback.
With no sun times the brightness window is the plain 06:00 to 22:00, never no
window (which would mean the minimum brightness all day).

**Work that must finish gets its own callback.** Each callback has its own
budget, and what comes last in a long one is what gets cut off. So startup hands
the applications to `events.autostart`, a 1 ms timer, instead of launching them
itself. Debug logging roughly doubles the Lua work of a callback, so an overrun
that passes unnoticed without it can become an error with it.

**Operations time themselves.** An operation that spent 20 ms or more itself,
not in what it called, or a whole callback of 40 ms or more, logs an `info`
record `slow` with `ms` and `own_ms`. The clock is `/proc/uptime` (hundredths of
a second), the only wall clock Lua has here. `aos hypr logs -p '*' | grep slow`
finds them; `aos hypr status` shows the sun lookup's state.

### Reloads and monitors

A config reload makes Hyprland forget its monitor settings and re-apply the
config's own. With no rule declared for a monitor that is its preferred mode and
an automatic scale (on nomad: 144 Hz, scale 1.5), so the panel did a modeset,
and then the `display` system set the real choice: a second one, two flickers
per reload. `display.declare` therefore registers the chosen mode, scale and
position as rules while the config loads (`Events.declare_monitors()`, called
from `hyprland.lua`), so Hyprland applies them once. Unlike `configure`, it does
not leave out a monitor that "already matches", because that match is about to
be wiped. After the reload the event path finds the monitor in place and sends
nothing.

### Adding to it

A new behaviour is a system (`plan.lua`, `apply.lua`, `init.lua`) whose entry
points are `ops.op(...)`, called from an event. Name it `system.thing` so the
debug file can select `system.*`.

---

## Window rules

How to write one: [`lua/rules/README.md`](../../modules/hyprland/lua/rules/README.md).

Rules are built from named pieces (`rules/compose.lua`). `rules/types.lua` lists
every match field and effect, for completion in the editor:

```lua
rule("Ferdium", { class = "^([Ff]erdium)$" }, t.float, c.size(0.60, 0.70))
```

Traits are bundles (`float`, `centered`, `pinned`, `no_blur`, `opaque`,
`panel`); a plain table works as a piece too. Later pieces win on a clash.

Tags put the matcher and the group's look together (`rules/tags.lua`): adding
an app to a group is one edit.

Hyprland evaluates rules in order and a later rule overrides an earlier one on
the same property, so the layer order is the precedence (`rules/layers.lua`,
general first, specific last):

1. `tags`: give windows their tags
2. `tag effects`: what each group looks like
3. `apps`: one app's quirks, overriding its group
4. `dialogs`: dialogs and pickers, overriding the app they belong to
5. `global`: rules for every window

The order is checked at load: duplicate names, or a rule matching a tag before
anything sets it, stop the config with a message.

---

## Testing

```bash
bash modules/hyprland/tests/run.sh      # all Lua suites, plain Lua 5.4, no Hyprland
bash modules/hyprland/tests/tools_test.sh  # `aos hypr`, against a fixture log (builds aos)
aos hypr dev test headless              # headless-monitor test in a running session
```

| Suite | Covers |
|-------|--------|
| `core_test` | ops, debug-file filtering, error handling, the log encoder and the strict JSON decoder, state files, daily rotation |
| `ipc_test` | the IPC registry (validation, optional arguments, logging, publishing) and the real entry points through the events module |
| `layouts_test` | saved monitor arrangements, pure: parsing, finding a setup, arranging, conflicts and how they resolve, snapshots |
| `monitors_test` | the display plan with saved arrangements, and the `set`/`save`/`reset` commands in port names |
| `automation_test` | the pause switches: durations, expiry, the state file, loading a broken or stale one |
| `workspaces_plan_test` | workspaces plans; differential against the old implementation when available |
| `pipeline_test` | log, skip, dedupe (and kinds that expire), dry run, invalidation, the workspaces system |
| `systems_test` | display (including skipping a monitor already in place), brightness (command, resend window), power, appearance, sun times, policy |
| `rules_test` | trait composition, layer order, tag consistency |
| `autostart_test` | autostart plans and commands, shutdown |
| `events_policy_test` | what host policy and battery state gate in the events; pausing and resuming through the entry points, timers, and surviving a reload |
| `config_smoke_test` | the whole config loads against a fake Hyprland |
| `hotplug_sim_test` | wonky monitor timing (late listings, lingering removals, flapping) |
| `tools_test.sh` | `aos`, `logs` (filters, archives, follow, colour), `explain`, `debug` (and its file read back by the config's parser), `ipc` (against a stub `hyprctl`), dev gating |
| `completion_test.zsh` | the zsh completions, in a real interactive zsh driven through a pty: type, Tab, Enter, check the arguments (run by `tools_test.sh`) |

The headless script creates and removes a headless monitor with
`hyprctl output create headless` and checks rules, binds and workspaces. A
headless monitor disappears instantly, so the simulation covers the timing a
real cable pull may have.

---

## API notes

- Monitor rule fields (`mode`, `cm`, `supports_hdr`, `sdrbrightness`, `sdr_min_luminance`, `desc:` output matching, empty-output fallback) → <https://wiki.hypr.land/configuring/core/monitors/>
- Event names (`monitor.added`, `monitor.removed`, `config.reloaded`, `hyprland.start`, `hyprland.shutdown`, ...) → <https://wiki.hypr.land/configuring/core/advanced-configuration/events/>
- **Lua API reference** (not fully documented on wiki): <https://alejandrominaya.github.io/hyprland-lua-docs/>
- **Not fully documented upstream** (verify at runtime):
  - Exact `HL.Monitor` fields from `hl.get_monitors()` and ordering
  - Whether `monitor.removed` fires before or after `hl.get_monitors()` drops the monitor on a real cable pull (the config handles both)
  - Whether `hl.monitor` resets omitted fields to defaults (we always pass explicit modes)
  - `hl.exec_cmd` failure reporting
