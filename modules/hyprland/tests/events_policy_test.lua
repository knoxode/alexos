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
local function run(policy, scenario, power)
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

  local counts, handlers, cmds = {}, {}, {}
  local function count(name)
    return function()
      counts[name] = (counts[name] or 0) + 1
    end
  end

  _G.hl = {
    on = function(event, fn)
      handlers[event] = fn
    end,
    timer = function() end,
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
  ops.configure({ sink = function() end, notify = function() end, read_rules = function() return "" end })
  local events = require("events")
  events.register()
  scenario(handlers)
  return counts, cmds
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

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
