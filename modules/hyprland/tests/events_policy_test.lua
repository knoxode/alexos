-- Tests that host policy gates what events do. Run from the repo root:
--   lua modules/hyprland/tests/events_policy_test.lua
--
-- The real events module runs against a fake Hyprland; only what policy
-- decides is checked here.

package.path = "modules/hyprland/lua/?.lua;modules/hyprland/lua/?/init.lua;" .. package.path

local BASE = {}
for name in pairs(package.loaded) do
  BASE[name] = true
end

local passed, failed = 0, 0

local function eq(actual, expected, what)
  if actual ~= expected then
    error(string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
  end
end

local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL " .. name .. "\n     " .. tostring(err))
  end
end

--- Run `scenario(handlers)` with the events module loaded under `policy`,
--- and return how often each Hyprland call happened, and the exec commands.
--- `power` is what the machine reports: nil = no battery, true = on AC,
--- false = on battery.
local function run(policy, scenario, power, state_dir)
  for name in pairs(package.loaded) do
    if not BASE[name] then
      package.loaded[name] = nil
    end
  end
  package.preload["host"] = function()
    return { hostname = "t", latitude = 0, longitude = 0, policy = policy }
  end
  package.preload["lib.sun"] = function()
    return { times = function() return nil end, effective = function() return nil, nil end }
  end
  package.preload["lib.power"] = function()
    return { is_on_AC = function() return power end }
  end

  local counts, handlers, cmds, timers = {}, {}, {}, {}
  local function count(name)
    return function()
      counts[name] = (counts[name] or 0) + 1
    end
  end

  _G.hl = {
    on = function(event, fn)
      handlers[event] = fn
    end,
    timer = function(fn, opts) timers[#timers + 1] = { fn = fn, ms = opts and opts.timeout, kind = opts and opts.type } end,
    get_monitors = function()
      return { {
        name = "eDP-1",
        description = "panel",
        focused = true,
        available_modes = { { width = 1920, height = 1080, refresh_rate = 60 } },
        active_workspace = { name = "1", windows = 1 },
      } }
    end,
    monitor = count("monitor"),
    exec_cmd = function(command)
      counts.exec_cmd = (counts.exec_cmd or 0) + 1
      cmds[#cmds + 1] = command
    end,
    config = count("config"),
    workspace_rule = count("workspace_rule"),
    bind = function()
      return { remove = function() end }
    end,
    dsp = { focus = function(t) return t end },
    dispatch = count("dispatch"),
    notification = { create = count("notification") },
  }

  local ops = require("core.ops")
  -- A state directory of its own, so nothing here touches the real one.
  if not state_dir then
    state_dir = os.tmpname()
    os.remove(state_dir)
    os.execute("mkdir -p '" .. state_dir .. "'")
  end
  ops.configure({ sink = function() end, notify = function() end, read_rules = function() return "" end, state_dir = state_dir })
  local events = require("events")
  events.register()
  scenario(handlers, timers)
  return counts, cmds, timers, state_dir
end

local function profiles(cmds)
  local found = {}
  for _, command in ipairs(cmds) do
    local profile = command:match("powerprofilesctl set (%S+)")
    if profile then
      found[#found + 1] = profile
    end
  end
  return table.concat(found, ",")
end

test("dynamic_monitors = true: startup, power change and monitor change all configure the display", function()
  local counts = run({ dynamic_monitors = true }, function(h)
    h["hyprland.start"]()
    OnBatteryHook()
    h["monitor.added"]({ name = "DP-1" })
  end)
  eq(counts.monitor, 3, "hl.monitor calls")
end)

test("dynamic_monitors = false: no runtime monitor settings, whichever event runs", function()
  local counts = run({ dynamic_monitors = false }, function(h)
    h["hyprland.start"]()
    OnBatteryHook()
    OnACHook()
    h["monitor.added"]({ name = "DP-1" })
    h["monitor.removed"]({ name = "DP-1" })
    h["config.reloaded"]()
  end)
  eq(counts.monitor, nil, "hl.monitor calls")
end)

test("dynamic_monitors = false still lays out workspaces and sets brightness", function()
  local counts = run({ dynamic_monitors = false }, function(h)
    h["hyprland.start"]()
  end)
  assert((counts.workspace_rule or 0) > 0, "workspace rules")
  assert((counts.exec_cmd or 0) > 0, "brightness / power exec")
end)

-- power profiles ------------------------------------------------------------------

test("no battery (node): startup sets no power profile, but still sets brightness", function()
  local counts, cmds = run({ dynamic_monitors = true }, function(h)
    h["hyprland.start"]()
  end, nil)
  eq(profiles(cmds), "", "power profiles")
  assert((counts.exec_cmd or 0) > 0, "brightness is still set")
end)

test("battery on AC: startup sets the performance profile; on battery, power-saver", function()
  local _, on_ac = run({ dynamic_monitors = true }, function(h)
    h["hyprland.start"]()
  end, true)
  eq(profiles(on_ac), "performance")

  local _, on_battery = run({ dynamic_monitors = true }, function(h)
    h["hyprland.start"]()
  end, false)
  eq(profiles(on_battery), "power-saver")
end)

test("the Noctalia hooks set the profile, whatever the machine reports", function()
  local _, cmds = run({ dynamic_monitors = true }, function()
    OnBatteryHook()
    OnACHook()
  end, nil)
  eq(profiles(cmds), "power-saver,performance")
end)

test("monitor events never touch power profiles", function()
  local _, cmds = run({ dynamic_monitors = true }, function(h)
    h["monitor.added"]({ name = "DP-1" })
    h["monitor.removed"]({ name = "DP-1" })
    h["config.reloaded"]()
  end, false)
  eq(profiles(cmds), "", "power profiles")
end)

test("ctx: has_battery is true only when a power state was reported", function()
  local ctx = require("ctx")
  eq(ctx.read({ policy = {}, monitors = {} }).has_battery, false, "no state reported")
  eq(ctx.read({ policy = {}, monitors = {} }).on_AC, true, "assumed on AC")
  eq(ctx.read({ policy = {}, monitors = {}, on_AC = true }).has_battery, true)
  eq(ctx.read({ policy = {}, monitors = {}, on_AC = false }).has_battery, true)
  eq(ctx.read({ policy = {}, monitors = {}, on_AC = false, has_battery = false }).has_battery, false, "explicit wins")
end)

-- autostart ------------------------------------------------------------------------

local APPS = {
  { name = "noctalia", command = "noctalia" },
  { name = "discord", command = "DiscordCanary", workspace = "special:apps silent" },
}

test("startup launches the policy's apps, after the session command and the layout", function()
  local counts, cmds = run({ dynamic_monitors = true, autostart = APPS }, function(h)
    h["hyprland.start"]()
  end, nil)
  local index = {}
  for i, command in ipairs(cmds) do
    if command:find("dbus%-update") then index.session = i end
    if command == "noctalia" then index.noctalia = i end
    if command == "DiscordCanary" then index.discord = i end
    if command:find("brightness%-set") then index.brightness = i end
  end
  assert(index.session and index.noctalia and index.discord, "session and both apps were launched")
  assert(index.brightness < index.session, "brightness is set before the session command")
  assert(index.session < index.noctalia, "session command before the apps")
  assert(index.noctalia < index.discord, "apps in the policy's order")
  assert((counts.workspace_rule or 0) > 0, "layout was applied")
end)

test("an empty or missing autostart list launches nothing", function()
  local _, none = run({ dynamic_monitors = true }, function(h)
    h["hyprland.start"]()
  end, nil)
  for _, command in ipairs(none) do
    assert(command ~= "noctalia" and command ~= "DiscordCanary", "launched " .. command)
  end
end)

test("monitor changes and reloads never relaunch the apps", function()
  local _, cmds = run({ dynamic_monitors = true, autostart = APPS }, function(h)
    h["monitor.added"]({ name = "DP-1" })
    h["config.reloaded"]()
  end, nil)
  for _, command in ipairs(cmds) do
    assert(command ~= "noctalia" and command ~= "DiscordCanary", "relaunched " .. command)
  end
end)

-- automation: pausing brightness and power profiles ---------------------------------------

local function brightness_cmds(cmds)
  local n = 0
  for _, command in ipairs(cmds) do
    if command:find("brightness-set", 1, true) then
      n = n + 1
    end
  end
  return n
end

local function ipc_call(...) require("core.ipc").call(...) end

--- The commands run so far. The harness returns them only at the end, so a
--- scenario reads them through hl.exec_cmd's own record.
local function seen()
  local list = {}
  local original = hl.exec_cmd
  hl.exec_cmd = function(command)
    list[#list + 1] = command
    return original(command)
  end
  return list
end

test("automation: a paused brightness is left alone by every event; power profiles still follow", function()
  local brightness_before, brightness_after, profiles_after
  run({ dynamic_monitors = true }, function(h)
    local list = seen()
    h["hyprland.start"]()
    brightness_before = brightness_cmds(list)
    ipc_call("automation.pause", "brightness")
    OnBatteryHook()
    OnACHook()
    h["monitor.added"]({ name = "DP-1" })
    h["config.reloaded"]()
    brightness_after = brightness_cmds(list)
    profiles_after = profiles(list)
  end, true)
  eq(brightness_before, 1, "startup sets it once")
  eq(brightness_after, 1, "nothing more while paused")
  eq(profiles_after, "performance,power-saver,performance", "power profiles carried on")
end)

test("automation: resume applies at once, even with the same value as a moment ago", function()
  local when_paused, resumed
  run({ dynamic_monitors = true }, function(h)
    local list = seen()
    h["hyprland.start"]()
    ipc_call("automation.pause", "brightness")
    when_paused = brightness_cmds(list)
    ipc_call("automation.resume", "brightness")
    resumed = brightness_cmds(list)
  end, true)
  eq(resumed, when_paused + 1, "the pipeline's memory of the last send does not hide it")
end)

test("automation: paused power profiles change nothing; resume sets the right one now", function()
  local after_pause, after_resume
  run({ dynamic_monitors = true }, function(h)
    local list = seen()
    h["hyprland.start"]()
    ipc_call("automation.pause", "power")
    OnBatteryHook()
    after_pause = profiles(list)
    ipc_call("automation.resume", "power")
    after_resume = profiles(list)
  end, true)
  eq(after_pause, "performance", "only the startup one")
  eq(after_resume, "performance,performance", "resumed: on AC, so performance")
end)

test("automation: resuming power on a machine with no battery sets nothing", function()
  local list_after
  run({ dynamic_monitors = true }, function(h)
    local list = seen()
    h["hyprland.start"]()
    ipc_call("automation.pause", "power")
    ipc_call("automation.resume", "power")
    list_after = profiles(list)
  end, nil)
  eq(list_after, "")
end)

test("automation: all pauses both, and resume all applies both", function()
  local n_b, n_p
  run({ dynamic_monitors = true }, function(h)
    local list = seen()
    h["hyprland.start"]()
    local b0, p0 = brightness_cmds(list), #profiles(list)
    ipc_call("automation.pause", "all")
    OnBatteryHook()
    eq(brightness_cmds(list), b0, "brightness paused")
    eq(#profiles(list), p0, "power paused")
    ipc_call("automation.resume", "all")
    n_b, n_p = brightness_cmds(list) - b0, #profiles(list) - p0
  end, true)
  eq(n_b, 1)
  assert(n_p > 0, "power applied on resume")
end)

test("automation: a timed pause sets a timer, and when it fires both are applied again", function()
  local list_b_before, list_b_after
  local _, _, timers = run({ dynamic_monitors = true }, function(h, timers)
    local list = seen()
    local clock = { now = os.time() }
    require("lib.automation").clock = function() return clock.now end
    h["hyprland.start"]()
    ipc_call("automation.pause", "brightness", "30m")
    local fire
    for _, timer in ipairs(timers) do
      if timer.kind == "oneshot" and timer.ms == 1800 * 1000 then
        fire = timer.fn
      end
    end
    assert(fire, "no 30 minute timer was set")
    list_b_before = brightness_cmds(list)
    clock.now = clock.now + 1801
    fire()
    list_b_after = brightness_cmds(list)
  end, true)
  eq(list_b_after, list_b_before + 1, "applied when the time ran out")
  assert(#timers > 0)
end)

test("automation: a timer that fires too early does nothing; pausing again moves the end", function()
  local before, after_early, after_late
  run({ dynamic_monitors = true }, function(h, timers)
    local list = seen()
    local clock = { now = os.time() }
    require("lib.automation").clock = function() return clock.now end
    h["hyprland.start"]()
    ipc_call("automation.pause", "brightness", "30m")
    ipc_call("automation.pause", "brightness", "2h")
    before = brightness_cmds(list)
    clock.now = clock.now + 1801
    for _, timer in ipairs(timers) do
      if timer.kind == "oneshot" and timer.ms == 1800 * 1000 then
        timer.fn()
      end
    end
    after_early = brightness_cmds(list)
    clock.now = clock.now + 7200
    for _, timer in ipairs(timers) do
      if timer.kind == "oneshot" and timer.ms == 7200 * 1000 then
        timer.fn()
      end
    end
    after_late = brightness_cmds(list)
  end, true)
  eq(after_early, before, "the first timer found it still paused")
  eq(after_late, before + 1, "the second ended it")
end)

test("automation: a bad duration or target is refused to the caller, and pauses nothing", function()
  local err1, err2
  run({ dynamic_monitors = true }, function(h)
    h["hyprland.start"]()
    err1 = select(2, pcall(ipc_call, "automation.pause", "brightness", "soon"))
    err2 = select(2, pcall(ipc_call, "automation.pause", "display"))
    eq(require("lib.automation").is_paused("brightness"), false, "nothing was paused by the refused calls")
    eq(require("lib.automation").is_paused("power"), false)
  end, true)
  assert(tostring(err1):find("duration must look like"), tostring(err1))
  assert(tostring(err2):find("must be one of brightness, power, all"), tostring(err2))
end)

test("automation: a pause survives a reload, and a pause that ran out while off does not", function()
  local first_dir
  local _, _, _, dir = run({ dynamic_monitors = true }, function(h)
    h["hyprland.start"]()
    ipc_call("automation.pause", "brightness")
    ipc_call("automation.pause", "power", "1h")
  end, true)
  first_dir = dir

  -- the config loads again, from the same state directory
  local brightness_on_start, profile_on_start
  run({ dynamic_monitors = true }, function(h)
    local list = seen()
    h["hyprland.start"]()
    brightness_on_start = brightness_cmds(list)
    profile_on_start = profiles(list)
  end, true, first_dir)
  eq(brightness_on_start, 0, "brightness still paused after the reload")
  eq(profile_on_start, "", "and so is power")

  -- the same directory two hours later: the power pause (1h) has run out
  run({ dynamic_monitors = true }, function(h)
    local list = seen()
    require("lib.automation").clock = function() return os.time() + 7200 end
    require("lib.automation").load()
    h["hyprland.start"]()
    brightness_on_start = brightness_cmds(list)
    profile_on_start = profiles(list)
  end, true, first_dir)
  eq(brightness_on_start, 0, "no end: still paused")
  eq(profile_on_start, "performance", "timed out: following the power source again")
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
