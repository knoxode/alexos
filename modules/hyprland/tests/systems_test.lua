-- Tests for the display, brightness, power and appearance systems, lib/sun
-- and policy. Run from the repo root:
--   lua modules/hyprland/tests/systems_test.lua
--
-- Display and brightness are also checked differentially against the old
-- implementation (from the hypr-lua worktree, skipped if absent).

package.path = "modules/hyprland/lua/?.lua;modules/hyprland/lua/?/init.lua;" .. package.path
local NEW_PATH = package.path

local OLD_ROOT = os.getenv("HOME") .. "/alexos/.worktrees/hypr-lua/modules/home/hyprland"
local OLD_AVAILABLE = io.open(OLD_ROOT .. "/helpers/monitors.lua", "r") ~= nil

local ops = require("core.ops")
local pipeline = require("core.pipeline")
local ctx_mod = require("ctx")

local passed, failed = 0, 0

local function eq(actual, expected, what)
  if actual ~= expected then
    error(string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
  end
end

local function test(name, fn)
  ops.reset()
  pipeline.invalidate()
  ops.configure({
    read_rules = function() return "" end,
    sink = function() end,
    notify = function() end,
    now = function() return "T" end,
  })
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL " .. name .. "\n     " .. tostring(err))
  end
end

local function ctx_for(monitors, on_AC)
  return ctx_mod.read({ policy = {}, monitors = monitors, on_AC = on_AC })
end

local function mode(w, h, r)
  return { width = w, height = h, refresh_rate = r }
end

local function mon(name, modes)
  return { name = name, description = "", focused = false, available_modes = modes }
end

-- display ------------------------------------------------------------------------

local MODE_POOLS = {
  {},
  { mode(1920, 1080, 60) },
  { mode(2560, 1600, 165), mode(2560, 1600, 60), mode(1920, 1080, 144) },
  { mode(3840, 2160, 60), mode(3840, 2160, 144), mode(2560, 1440, 240) },
  { mode(1280, 720, 60), mode(640, 480, 60), mode(7680, 4320, 30) },
  { mode(1920, 1080, 60), mode(1920, 1080, 144), mode(1920, 1080, 120) },
  { mode(1920, 1080, 60.01), mode(1920, 1080, 60.0), mode(1920, 1080, 59.94), mode(2560, 1440, 75) },
}

test("display: picks the biggest mode within the refresh ceiling, scale 2 at 4K", function()
  local display_plan = require("systems.display.plan")

  local ac = display_plan.modes(ctx_for({ mon("eDP-1", { mode(2560, 1600, 165), mode(2560, 1600, 60), mode(1920, 1080, 144) }) }, true))
  eq(#ac, 1)
  eq(ac[1].mode, "2560x1600@165.000")
  eq(ac[1].position, "auto")
  eq(ac[1].scale, 1)

  local battery = display_plan.modes(ctx_for({ mon("eDP-1", { mode(2560, 1600, 165), mode(2560, 1600, 60) }) }, false))
  eq(battery[1].mode, "2560x1600@60.000", "battery caps the refresh rate")

  local uhd = display_plan.modes(ctx_for({ mon("DP-1", { mode(3840, 2160, 144) }) }, true))
  eq(uhd[1].scale, 2)
end)

test("display: second monitor goes to the right; none or three plan nothing", function()
  local display_plan = require("systems.display.plan")
  local pair = display_plan.modes(ctx_for({ mon("eDP-1", { mode(1920, 1080, 60) }), mon("DP-1", { mode(1920, 1080, 60) }) }, true))
  eq(pair[1].position, "auto")
  eq(pair[2].position, "auto-right")
  eq(#display_plan.modes(ctx_for({}, true)), 0)
  local three = { mon("a", { mode(1920, 1080, 60) }), mon("b", { mode(1920, 1080, 60) }), mon("c", { mode(1920, 1080, 60) }) }
  eq(#display_plan.modes(ctx_for(three, true)), 0)
end)

test("display: a monitor with no usable mode is left alone, the other still configured", function()
  local display_plan = require("systems.display.plan")
  local actions = display_plan.modes(ctx_for({ mon("eDP-1", {}), mon("DP-1", { mode(1920, 1080, 60) }) }, true))
  eq(#actions, 1)
  eq(actions[1].output, "DP-1")
end)

local function live(name, modes, w, h, r, scale, x, y)
  local m = mon(name, modes)
  m.width, m.height, m.refresh_rate, m.scale = w, h, r, scale
  if x ~= nil then m.position = { x = x, y = y } end  -- the live shape: position = { x, y }
  return m
end

test("display: a monitor already in the planned mode is not re-sent", function()
  local display_plan = require("systems.display.plan")
  local modes = { mode(1920, 1080, 143.999), mode(1920, 1080, 59.995) }
  -- live refresh differs from the mode list by float noise, as on the real panel
  local ac = display_plan.modes(ctx_for({ live("eDP-1", modes, 1920, 1080, 143.99899, 1, 0, 0) }, true))
  eq(#ac, 0)
  -- on battery the target is 60 Hz: a real change, so it is sent
  local battery = display_plan.modes(ctx_for({ live("eDP-1", modes, 1920, 1080, 143.99899, 1, 0, 0) }, false))
  eq(#battery, 1)
  eq(battery[1].mode, "1920x1080@59.995")
end)

test("display: each way a monitor can differ still sends the action", function()
  local display_plan = require("systems.display.plan")
  local modes = { mode(1920, 1080, 143.999) }
  local function planned(w, h, r, s, x, y)
    return #display_plan.modes(ctx_for({ live("eDP-1", modes, w, h, r, s, x, y) }, true))
  end
  eq(planned(1920, 1080, 143.999, 1, 0, 0), 0)
  eq(planned(1280, 720, 143.999, 1, 0, 0), 1)   -- another resolution
  eq(planned(1920, 1080, 60, 1, 0, 0), 1)       -- another refresh rate
  eq(planned(1920, 1080, 143.999, 2, 0, 0), 1)  -- another scale
  eq(planned(1920, 1080, 143.999, 1, 1920, 0), 1) -- moved off the origin
  eq(planned(1920, 1080, 143.999, 1, nil, nil), 1) -- position unknown
  eq(#display_plan.modes(ctx_for({ mon("eDP-1", modes) }, true)), 1) -- nothing known: send
end)

test("display: auto-right is always re-sent", function()
  local display_plan = require("systems.display.plan")
  local modes = { mode(1920, 1080, 60) }
  local actions = display_plan.modes(ctx_for({
    live("eDP-1", modes, 1920, 1080, 60, 1, 0, 0),
    live("DP-1", modes, 1920, 1080, 60, 1, 1920, 0),
  }, true))
  eq(#actions, 1)
  eq(actions[1].output, "DP-1")
end)

test("display: differential, same configs as the old helpers.monitors", function()
  if not OLD_AVAILABLE then
    print("      (skipped: old implementation not found)")
    return
  end
  _G.hl = { notification = { create = function() end } }
  package.loaded["helpers.notify"] = nil
  package.loaded["helpers.monitors"] = nil
  package.path = NEW_PATH .. ";" .. OLD_ROOT .. "/?.lua"
  local old = require("helpers.monitors")
  package.path = NEW_PATH
  local display_plan = require("systems.display.plan")

  local cases = 0
  local names = { "eDP-1", "DP-1", "HDMI-A-1" }

  for count = 1, 2 do
    for on_AC = 0, 1 do
      local combos = { {} }
      for _ = 1, count do
        local nxt = {}
        for _, combo in ipairs(combos) do
          for pool = 1, #MODE_POOLS do
            for name = 1, #names do
              local copy = { table.unpack(combo) }
              copy[#copy + 1] = { pool, name }
              nxt[#nxt + 1] = copy
            end
          end
        end
        combos = nxt
      end

      for _, combo in ipairs(combos) do
        local monitors = {}
        for _, pick in ipairs(combo) do
          monitors[#monitors + 1] = mon(names[pick[2]], MODE_POOLS[pick[1]])
        end

        local ac = on_AC == 1
        local max_refresh = ac and math.huge or 60.01
        local expected = {}
        for _, m in ipairs(monitors) do
          local cfg = old.build_config(m, #monitors, max_refresh)
          if cfg then
            expected[#expected + 1] = cfg
          end
        end

        local actual = display_plan.modes(ctx_for(monitors, ac))
        local label = string.format("count=%d ac=%s combo=%d", count, tostring(ac), cases)
        eq(#actual, #expected, "action count " .. label)
        for i, cfg in ipairs(expected) do
          eq(actual[i].output, cfg.output, "output " .. label)
          eq(actual[i].mode, cfg.mode, "mode " .. label)
          eq(actual[i].position, cfg.position, "position " .. label)
          eq(actual[i].scale, cfg.scale, "scale " .. label)
        end
        cases = cases + 1
      end
    end
  end
  assert(cases > 500, "expected many cases, ran " .. cases)
  print(string.format("      (%d display differential cases)", cases))
end)

-- brightness ---------------------------------------------------------------------

local function epoch(h, m)
  return os.time({ year = 2026, month = 12, day = 21, hour = h, min = m or 0, sec = 0 })
end

test("brightness: dark outside the window, a smooth ramp inside, lower maximum on battery", function()
  local plan = require("systems.brightness.plan")
  local s, e = epoch(6), epoch(22)
  eq(plan.calculate(true, epoch(3), s, e), 1, "night")
  eq(plan.calculate(true, epoch(14), s, e), 100, "midday on AC")
  eq(plan.calculate(false, epoch(14), s, e), 25, "midday on battery")
  assert(plan.calculate(true, epoch(6, 30), s, e) < plan.calculate(true, epoch(7), s, e), "rising")
  eq(plan.calculate(true, epoch(14), nil, nil), 1, "unknown window means minimum")
  eq(plan.calculate(true, epoch(14), e, s), 1, "inverted window means minimum")
end)

test("brightness: differential, same percentages as the old helpers.brightness", function()
  if not OLD_AVAILABLE then
    print("      (skipped: old implementation not found)")
    return
  end
  local plan = require("systems.brightness.plan")

  local window_start, window_end = epoch(6), epoch(22)
  local windows = {
    { window_start, window_end },
    { epoch(5, 12), epoch(23, 40) },
    { epoch(6), epoch(6, 20) }, -- very short window: transition is half of it
    { nil, nil },
    { window_end, window_start },
  }

  local real_time = os.time
  local fake_now
  os.time = function(t)
    if t then
      return real_time(t)
    end
    return fake_now
  end

  local current
  package.loaded["helpers.sun"] = {
    GetEffectiveSunTimes = function()
      return current[1], current[2]
    end,
  }
  package.loaded["helpers.notify"] = nil
  package.loaded["helpers.brightness"] = nil
  package.path = NEW_PATH .. ";" .. OLD_ROOT .. "/?.lua"
  _G.hl = { notification = { create = function() end }, exec_cmd = function() end }
  local old = require("helpers.brightness")
  package.path = NEW_PATH

  local cases = 0
  local ok, err = pcall(function()
    for _, window in ipairs(windows) do
      current = window
      for minute = 0, 24 * 60, 7 do
        for _, offset in ipairs({ 0, 1, -1 }) do
          for ac = 0, 1 do
            fake_now = real_time({ year = 2026, month = 12, day = 21, hour = 0, min = 0, sec = 0 }) + minute * 60 + offset
            local expected = old.calculate(ac == 1)
            local actual = plan.calculate(ac == 1, fake_now, window[1], window[2])
            eq(actual, expected, string.format("minute=%d offset=%d ac=%d", minute, offset, ac))
            cases = cases + 1
          end
        end
      end
    end
  end)

  os.time = real_time
  package.loaded["helpers.sun"] = nil
  assert(ok, err)
  print(string.format("      (%d brightness differential cases)", cases))
end)

-- lib/sun ------------------------------------------------------------------------

package.preload["host"] = function()
  return { hostname = "t", latitude = 1.5, longitude = -2.5, policy = nil }
end

test("sun: effective window widens for early sunrise or late sunset, never narrows", function()
  local sun = require("lib.sun")
  local now = epoch(12)
  local s, e = sun.effective({ sunrise = epoch(4, 30), sunset = epoch(23, 10) }, now)
  eq(s, epoch(4, 30))
  eq(e, epoch(23, 10))
  s, e = sun.effective({ sunrise = epoch(8), sunset = epoch(16) }, now)
  eq(s, epoch(6), "stays at 06:00")
  eq(e, epoch(22), "stays at 22:00")
  local default_start, default_end = sun.effective(nil, now)
  eq(default_start, epoch(6), "no sun times: the plain window starts at 06:00")
  eq(default_end, epoch(22), "and ends at 22:00, not no window at all")
end)

test("sun: times only reads the file, and starts the lookup in the background, at most hourly", function()
  local sun = require("lib.sun")
  sun.reset()
  local now = epoch(12)
  local today = os.date("%Y-%m-%d", now)
  local started, reads, saved = {}, 0, nil
  local io = {
    read = function() reads = reads + 1; return saved end,
    start = function(lat, lon) started[#started + 1] = { lat, lon } end,
  }

  -- nothing saved: nothing to give yet, and the lookup is started once
  eq(sun.times(now, io), nil)
  eq(#started, 1, "started")
  eq(started[1][1], 1.5, "latitude from host.lua")
  eq(started[1][2], -2.5, "longitude from host.lua")
  eq(sun.times(now + 60, io), nil)
  eq(#started, 1, "not started again within the hour")
  sun.times(now + 3601, io)
  eq(#started, 2, "started again after an hour")

  -- the file's own attempt time counts too: a reload (a fresh Lua state) must not retry at once
  sun.reset(); started = {}
  saved = { tried = now - 600, error = "no answer" }
  eq(sun.times(now, io), nil)
  eq(#started, 0, "tried ten minutes ago, by an earlier Lua state: not again")
  saved = { tried = now - 4000, error = "no answer" }
  sun.times(now, io)
  eq(#started, 1, "tried over an hour ago: again")

  -- yesterday's data is not today's
  sun.reset(); started = {}
  saved = { date = "2000-01-01", sunrise = epoch(7), sunset = epoch(17), tried = now - 100000 }
  eq(sun.times(now, io), nil)
  eq(#started, 1)

  -- today's data: returned, and cached so the file is not read again
  sun.reset(); started = {}; reads = 0
  saved = { date = today, sunrise = epoch(7), sunset = epoch(17), tried = now - 10 }
  eq(sun.times(now, io).sunrise, epoch(7))
  sun.times(now + 600, io)
  eq(reads, 1, "read once for the day")
  eq(#started, 0)

  -- a damaged file means nothing, not an error
  sun.reset()
  saved = { date = today, sunrise = "soon", sunset = epoch(17) }
  eq(sun.times(now, io), nil)
  sun.reset()
end)

test("sun: the lookup is a command that returns at once, run through the host", function()
  local sun = require("lib.sun")
  sun.reset()
  local ran = {}
  local saved_hl = _G.hl
  _G.hl = { exec_cmd = function(command) ran[#ran + 1] = command end }
  sun.times(epoch(12), { read = function() return nil end })
  _G.hl = saved_hl
  eq(#ran, 1)
  eq(ran[1], "aos hypr sun fetch 1.5 -2.5")
  sun.reset()
end)

-- power, appearance ----------------------------------------------------------------

test("power: performance on AC, power-saver on battery", function()
  local plan = require("systems.power.plan")
  eq(plan.plan(ctx_for({}, true))[1].profile, "performance")
  eq(plan.plan(ctx_for({}, false))[1].profile, "power-saver")
end)

test("appearance: laptops have their own profile on AC, desktops keep blur", function()
  local plan = require("systems.appearance.plan")
  eq(plan.plan(ctx_for({}, true))[1].profile, "laptop")
  eq(plan.plan(ctx_for({}, nil))[1].profile, "desktop", "no power state reported")
  local told = ctx_mod.read({ policy = {}, monitors = {}, on_AC = false, has_battery = false })
  eq(plan.plan(told)[1].profile, "desktop", "a mouse running on battery does not make a desktop a laptop")
  eq(plan.plan(ctx_for({}, false))[1].profile, "battery")
end)

-- appliers -----------------------------------------------------------------------

test("appliers: translate actions to Hyprland calls; unknown actions are errors", function()
  local calls = {}
  local host = {
    monitor = function(t) calls[#calls + 1] = string.format("monitor %s %s %s %s", t.output, t.mode, t.position, t.scale) end,
    exec_cmd = function(c) calls[#calls + 1] = "exec " .. c end,
    config = function(t) calls[#calls + 1] = "config " .. tostring(t.decoration.blur.enabled) end,
  }

  require("systems.display.apply").apply({ { kind = "monitor", output = "DP-1", mode = "1920x1080@60.000", position = "auto", scale = 1 } }, host)
  require("systems.brightness.apply").apply({ { kind = "brightness", percent = 42 } }, host)
  require("systems.power.apply").apply({ { kind = "powerprofile", profile = "power-saver" } }, host)
  require("systems.appearance.apply").apply({ { kind = "decoration", profile = "battery" } }, host)
  require("systems.appearance.apply").apply({ { kind = "decoration", profile = "laptop" } }, host)
  require("systems.appearance.apply").apply({ { kind = "decoration", profile = "desktop" } }, host)

  eq(calls[1], "monitor DP-1 1920x1080@60.000 auto 1")
  eq(calls[2], "exec noctalia msg brightness-set '*' 42")
  eq(calls[3], "exec powerprofilesctl set power-saver")
  eq(calls[4], "config false", "battery turns blur off")
  eq(calls[5], "config false", "so does a laptop on AC")
  eq(calls[6], "config true", "a desktop has it on")

  for _, apply in ipairs({ "display", "brightness", "power", "appearance" }) do
    local ok = pcall(require("systems." .. apply .. ".apply").apply, { { kind = "teleport" } }, host)
    eq(ok, false, apply .. " rejects unknown kinds")
  end
  eq(pcall(require("systems.power.apply").apply, { { kind = "powerprofile", profile = "rm -rf" } }, host), false, "profile is validated before it reaches a shell")
end)

-- the systems end to end ------------------------------------------------------------

local function stub_hl()
  local log = {}
  _G.hl = {
    monitor = function(t) log[#log + 1] = "monitor " .. t.output end,
    exec_cmd = function(c) log[#log + 1] = "exec " .. c end,
    config = function(t) log[#log + 1] = "config blur=" .. tostring(t.decoration.blur.enabled) end,
  }
  return log
end

test("display system: applies on every call (nothing is deduplicated)", function()
  local log = stub_hl()
  local display = require("systems.display")
  local ctx = ctx_for({ mon("eDP-1", { mode(1920, 1080, 60) }) }, true)
  display.configure(ctx)
  display.configure(ctx)
  eq(#log, 2)
end)

test("display system: static rules from the policy go straight to hl.monitor", function()
  local rules = {}
  _G.hl = { monitor = function(t) rules[#rules + 1] = t.output end }
  local display = require("systems.display")
  display.apply_rules({ { output = "desc:A" }, { output = "" } })
  eq(#rules, 2)
  eq(rules[1], "desc:A")
  display.apply_rules(nil)
end)

test("appearance system: a profile is applied once; a reload applies it again", function()
  local log = stub_hl()
  local appearance = require("systems.appearance")
  local battery = ctx_for({}, false)
  appearance.update(battery)
  appearance.update(battery)
  eq(#log, 1, "second identical profile skipped")
  appearance.update(ctx_for({}, true))
  eq(#log, 2, "a different profile applies")
  pipeline.invalidate()
  appearance.update(ctx_for({}, true))
  eq(#log, 3, "after a reload it applies again")
end)

test("power system: sets the profile on every call", function()
  local log = stub_hl()
  local power = require("systems.power")
  power.configure(ctx_for({}, true))
  power.configure(ctx_for({}, true))
  eq(#log, 2)
  eq(log[1], "exec powerprofilesctl set performance")
end)

local function brightness_system(clock)
  local pipeline = require("core.pipeline")
  pipeline.invalidate()
  pipeline.clock = clock or function() return 1000 end
  local log = stub_hl()
  package.loaded["lib.sun"] = {
    times = function() return { sunrise = 0, sunset = 0 } end,
    effective = function() return nil, nil end,
  }
  package.loaded["systems.brightness"] = nil
  return require("systems.brightness"), log, pipeline
end

local function brightness_done(pipeline)
  pipeline.clock = os.time
  pipeline.invalidate()
  package.loaded["lib.sun"] = nil
  package.loaded["systems.brightness"] = nil
end

test("brightness system: uses the sun window; a repeat within a minute is not re-sent", function()
  local now = 1000
  local brightness, log, pipeline = brightness_system(function() return now end)
  brightness.update(ctx_for({}, true))
  eq(#log, 1)
  eq(log[1], "exec noctalia msg brightness-set '*' 1", "unknown window means minimum")
  now = 1030
  brightness.update(ctx_for({}, true))
  eq(#log, 1, "the same value 30 s later is not sent again")
  now = 1059
  brightness.update(ctx_for({}, true))
  eq(#log, 1, "nor at 59 s: the repeats did not extend the window")
  now = 1061
  brightness.update(ctx_for({}, true))
  eq(#log, 2, "after a minute it is sent again, as the periodic refresh intends")
  brightness_done(pipeline)
end)

test("brightness system: a different value is sent at once", function()
  local brightness, log, pipeline = brightness_system()
  brightness.update(ctx_for({}, true))
  -- inside the window, with a window that makes it brighter
  package.loaded["lib.sun"] = {
    times = function() return { sunrise = 0, sunset = 0 } end,
    effective = function(_, now) return now - 3600, now + 3600 end,
  }
  package.loaded["systems.brightness"] = nil
  brightness = require("systems.brightness")
  brightness.update(ctx_for({}, true))
  eq(#log, 2, "a new percent is not held back by the window")
  brightness_done(pipeline)
end)

test("brightness system: the host's command is used, and changing it re-sends", function()
  local brightness, log, pipeline = brightness_system()
  local function with(command)
    return ctx_mod.read({ policy = { brightness_command = command }, monitors = {}, on_AC = true })
  end
  brightness.update(with("brightnessctl set {percent}%"))
  eq(log[1], "exec brightnessctl set 1%")
  brightness.update(with("brightnessctl set {percent}%"))
  eq(#log, 1, "same command and value: not re-sent")
  brightness.update(with("light -S {percent}"))
  eq(#log, 2, "another command is a different action, sent at once")
  eq(log[2], "exec light -S 1")
  brightness_done(pipeline)
end)

test("brightness plan and apply: the command carries {percent}, with a default", function()
  local plan = require("systems.brightness.plan")
  local actions = plan.plan(ctx_for({}, true), 0, nil, nil)
  eq(actions[1].command, "noctalia msg brightness-set '*' {percent}", "default command")
  local custom = plan.plan(ctx_mod.read({ policy = { brightness_command = "x {percent}" }, monitors = {}, on_AC = true }), 0, nil, nil)
  eq(custom[1].command, "x {percent}")

  local ran = {}
  local host = { exec_cmd = function(c) ran[#ran + 1] = c end }
  local apply = require("systems.brightness.apply").apply
  apply({ { kind = "brightness", percent = 42, command = "set {percent} and {percent}%" } }, host)
  eq(ran[1], "set 42 and 42%", "every placeholder is replaced")
  apply({ { kind = "brightness", percent = 7 } }, host)
  eq(ran[2], "noctalia msg brightness-set '*' 7", "no command in the action: the default")
end)

test("dryrun on a system: appearance logs the plan and changes nothing", function()
  ops.configure({ read_rules = function() return "appearance.apply dryrun" end })
  local log = stub_hl()
  require("systems.appearance").update(ctx_for({}, false))
  eq(#log, 0)
end)

-- policy -------------------------------------------------------------------------------

test("policy: defaults fill what host.lua leaves out; host values win", function()
  package.loaded["policy"] = nil
  package.preload["host"] = function()
    return { hostname = "t", policy = { primary = "internal", dynamic_monitors = false, monitor_rules = { { output = "x" } } } }
  end
  package.loaded["host"] = nil
  local policy = require("policy")
  eq(policy.primary, "internal")
  eq(policy.dynamic_monitors, false)
  eq(policy.repair_stale, true, "default")
  eq(policy.automatic_brightness, true, "default")
  eq(policy.monitor_rules[1].output, "x")

  package.loaded["policy"] = nil
  package.loaded["host"] = nil
  package.preload["host"] = function()
    return { hostname = "t" }
  end
  policy = require("policy")
  eq(policy.primary, "external", "older host.lua without a policy still loads")
  eq(#policy.monitor_rules, 0)
end)

test("display: declare registers the choice even for a monitor that already matches", function()
  -- A reload wipes what is live, so at load time "already in place" means
  -- nothing: the rule must be declared anyway, or Hyprland resets the monitor.
  local display = require("systems.display")
  local modes = { mode(1920, 1080, 143.999), mode(1920, 1080, 59.995) }
  local matching = ctx_for({ live("eDP-1", modes, 1920, 1080, 59.995, 1, 0, 0) }, false)
  eq(#require("systems.display.plan").modes(matching), 0, "the plain plan leaves it out")
  local rules = {}
  local saved_hl = _G.hl
  _G.hl = { monitor = function(rule) rules[#rules + 1] = rule end }
  display.declare(matching)
  _G.hl = saved_hl
  eq(#rules, 1, "one rule declared")
  eq(rules[1].output, "eDP-1")
  eq(rules[1].mode, "1920x1080@59.995")
  eq(rules[1].scale, 1)
  eq(rules[1].position, "auto")
end)

test("display: declare plans nothing when there are no monitors, and leaves the pipeline alone", function()
  local display = require("systems.display")
  local calls = 0
  local saved_hl = _G.hl
  _G.hl = { monitor = function() calls = calls + 1 end }
  display.declare(ctx_for({}, true))
  _G.hl = saved_hl
  eq(calls, 0)
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
