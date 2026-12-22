# Hyprland Architecture

**Config format**: Lua (Hyprland 0.55+). Hyprland itself is installed by the
NixOS module (`programs.hyprland`); this module only places its configuration,
through [Hjem](https://github.com/feel-co/hjem), into `~/.config/hypr/`.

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
  default.nix        Hjem wiring; generates host.lua, devices.lua, .luarc.json
  tests/             Plain-Lua tests (run.sh runs them all)
  lua/
    hyprland.lua     Entry point: requires and policy-dependent setup only
    policy.lua       Host policy with defaults (reads the generated host.lua)
    ctx.lua          Pure snapshot of monitors, power and policy
    events/          Hyprland events and timers, as operations
    core/            ops (operations, log, debug filter), pipeline, json, rules
    systems/         workspaces, display, brightness, power, appearance, autostart
                     (each: plan.lua pure, apply.lua thin, init.lua wiring)
    lib/             Edge code: power source (sysfs), sun times (network)
    rules/           Window rules: compose, tags, apps, dialogs, system, layers
    settings/        Static hl.config: animations appearance env gpu layouts misc
                     permissions (not loaded: all commented out) render
    binds.lua        shared.lua  special_terminal.lua  workspace_rules.lua
```

---

## Deployment and live editing

Hjem links one file per Lua file, listed from the directory at build time, so a
new module is picked up on the next build with no list to edit. NixOS owns the
packages and the polkit agent; Home Manager no longer touches Hyprland.

| File | Source |
|------|--------|
| `host.lua` | `hosts/<host>/default.nix` (`alexos.host.hyprland`): hostname, coordinates, host policy, autostart |
| `devices.lua` | the same: keyboard layout per device |
| `.luarc.json` | the Hyprland package's Lua stubs, for editors |

These three are store files: change the host's options and rebuild.

The rest are store links too. For live editing without a rebuild:

- **Main checkout**: `hjem-impure` replaces the links with links into
  `~/alexos/modules/hyprland/lua`. The next rebuild restores the pure links.
- **Any other worktree**: `bash scripts/hypr-relink.sh on` (and `off`) links the
  config at that worktree's Lua and puts back exactly what was there. Set
  `HOST_LUA=<store path of a built host.lua>` when the worktree's host policy is
  newer than the running generation's.

After either, `hyprctl reload` loads the change.

---

## Host policy

`alexos.host.hyprland.policy` in `hosts/<host>/default.nix`:

| Option | Meaning |
|--------|---------|
| `primary` | With two monitors, workspaces 1-5 go on the primary, 6-10 on the other. `"internal"` keeps 1-5 on `eDP-1`; `"external"` (default) moves them to the other monitor |
| `primaryDesc` | Description prefix of a fixed primary monitor; wins over `primary` |
| `repairStale` | Put a monitor that comes up on an empty out-of-range workspace back on its own range |
| `dynamicMonitors` | Choose modes and positions from the monitors present |
| `automaticBrightness` | Follow AC/battery and the sun |
| `monitorRules` | Declarative `hl.monitor()` rules, applied while the config loads |

`alexos.host.hyprland.autostart` is a set of named entries (`enable`, `command`,
`workspace`, `prefix`, `suffix`, `order`). The final command is
`prefix command suffix`. Defaults live in `modules/hyprland/default.nix`; a host
adds, changes or switches one off:

```nix
autostart.spotify.enable = false;
autostart.signal = { command = "signal-desktop"; prefix = "uwsm app --"; order = 30; };
```

The options are serialised into `host.lua` by `lib.generators.toLua`, and
`policy.lua` fills in defaults for anything missing.

---

## Systems

| System | Plans | Pipeline |
|--------|-------|----------|
| `workspaces` | `rule` and `bind` (layout), `focus` (repair, restore) | rules and binds are state: identical ones are skipped; focus always runs |
| `display` | `monitor` (mode, position, scale per monitor) | applied every time |
| `brightness` | `brightness` (percent from the sun curve) | applied every time |
| `power` | `powerprofile` | applied every time |
| `appearance` | `decoration` (blur/shadow profile) | the same profile is skipped |
| `autostart` | `shell` and `launch` | once per session |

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
`path`, `msg`, `data`):

```bash
tail -f ~/.local/state/hypr/alexos.jsonl | jq -c '{path, level, msg}'
jq -c 'select(.level == "error")' ~/.local/state/hypr/alexos.jsonl
jq -c 'select(.path | startswith("events.monitorChange"))' ~/.local/state/hypr/alexos.jsonl
```

Records carry nested `data` (the plan, the context), so state over time is in
the log. Notifications are for errors only.

### Adding to it

A new behaviour is a system (`plan.lua`, `apply.lua`, `init.lua`) whose entry
points are `ops.op(...)`, called from an event. Name it `system.thing` so the
debug file can select `system.*`.

---

## Window rules

Rules are built from named pieces (`rules/compose.lua`):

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
bash modules/hyprland/tests/run.sh      # all suites, plain Lua 5.4, no Hyprland
bash scripts/hypr-workspace-test.sh     # headless-monitor test in a running session
```

| Suite | Covers |
|-------|--------|
| `core_test` | ops, debug-file filtering, error handling, the log encoder |
| `workspaces_plan_test` | workspaces plans; differential against the old implementation when available |
| `pipeline_test` | log, skip, dedupe, dry run, invalidation, the workspaces system |
| `systems_test` | display, brightness, power, appearance, sun times, policy |
| `rules_test` | trait composition, layer order, tag consistency |
| `autostart_test` | autostart plans and commands, shutdown |
| `events_policy_test` | what host policy and battery state gate in the events |
| `config_smoke_test` | the whole config loads against a fake Hyprland |
| `hotplug_sim_test` | wonky monitor timing (late listings, lingering removals, flapping) |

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
