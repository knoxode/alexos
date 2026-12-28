-- Tests for saved monitor arrangements in the display plan, and for the edit
-- commands (systems/display/edit.lua). Run from the repo root:
--   lua modules/hyprland/tests/monitors_test.lua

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

local lines = {}

local function test(name, fn)
  for module in pairs(package.loaded) do
    if not BASE[module] then
      package.loaded[module] = nil
    end
  end
  lines = {}
  local ops = require("core.ops")
  ops.reset()
  ops.configure({
    read_rules = function() return "" end,
    sink = function(line) lines[#lines + 1] = line end,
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

local function logged(text)
  for _, line in ipairs(lines) do
    if line:find(text, 1, true) then
      return true
    end
  end
  return false
end

local function mode(w, h, r) return { width = w, height = h, refresh_rate = r } end

--- A monitor as the snapshot has it. Live fields are optional.
local function monitor(name, desc, modes, live)
  local m = { name = name, description = desc, focused = false, available_modes = modes }
  for k, v in pairs(live or {}) do m[k] = v end
  return m
end

local LAPTOP = "BOE laptop"
local DELL = "Dell U2720Q"
local LG = "LG ultrawide"

local function laptop(live) return monitor("eDP-1", LAPTOP, { mode(1920, 1080, 143.999), mode(1920, 1080, 59.995) }, live) end
local function dell(live) return monitor("DP-1", DELL, { mode(2560, 1440, 59.95), mode(2560, 1440, 144), mode(1920, 1080, 60) }, live) end
local function lg(live) return monitor("DP-2", LG, { mode(3440, 1440, 100), mode(2560, 1080, 60) }, live) end

local function ctx_for(monitors, db, on_AC)
  return require("ctx").read({ policy = {}, monitors = monitors, on_AC = on_AC ~= false, layouts = db })
end

local function db_with(setup, monitors)
  local layouts = require("lib.layouts")
  local db = layouts.empty()
  db.setups = { setup }
  db.monitors = monitors or {}
  return db
end

local function by_output(actions)
  local out = {}
  for _, a in ipairs(actions) do out[a.output] = a end
  return out
end

-- the plan with saved layouts ---------------------------------------------------------------------

test("a saved setup gives explicit positions", function()
  local plan = require("systems.display.plan")
  local db = db_with({ members = { DELL, LAPTOP }, layout = { [DELL] = { position = "left-of:" .. LAPTOP } } })
  local a = by_output(plan.modes(ctx_for({ laptop(), dell() }, db)))
  eq(a["DP-1"].position, "0x0")
  eq(a["eDP-1"].position, "2560x0", "the laptop sits right of the 2560-wide Dell")
end)

test("positions use the size after scale: a Dell at scale 2 is 1280 wide", function()
  local plan = require("systems.display.plan")
  local db = db_with(
    { members = { DELL, LAPTOP }, layout = { [DELL] = { position = "left-of:" .. LAPTOP } } },
    { [DELL] = { scale = 2 } }
  )
  local a = by_output(plan.modes(ctx_for({ laptop(), dell() }, db)))
  eq(a["DP-1"].scale, 2)
  eq(a["eDP-1"].position, "1280x0")
end)

test("a saved setup works for any number of monitors", function()
  local plan = require("systems.display.plan")
  local db = db_with({ members = { DELL, LAPTOP, LG }, layout = {
    [LAPTOP] = { position = "0,0" }, [DELL] = { position = "right-of:" .. LAPTOP }, [LG] = { position = "below:" .. LAPTOP },
  } })
  local a = by_output(plan.modes(ctx_for({ laptop(), dell(), lg() }, db)))
  eq(a["eDP-1"].position, "0x0")
  eq(a["DP-1"].position, "1920x0")
  eq(a["DP-2"].position, "0x1080")
end)

test("three monitors with nothing saved are still left to Hyprland", function()
  local plan = require("systems.display.plan")
  eq(#plan.modes(ctx_for({ laptop(), dell(), lg() }, nil)), 0)
  eq(#plan.modes(ctx_for({ laptop(), dell(), lg() }, require("lib.layouts").empty())), 0)
  local other = db_with({ members = { "X", "Y" }, layout = {} })
  eq(#plan.modes(ctx_for({ laptop(), dell(), lg() }, other)), 0, "a setup for other monitors does not count")
end)

test("a setup for part of what is connected is the base: the rest go to the right", function()
  local plan = require("systems.display.plan")
  local db = db_with({ members = { DELL, LAPTOP }, layout = { [DELL] = { position = "left-of:" .. LAPTOP } } })
  local a = by_output(plan.modes(ctx_for({ laptop(), dell(), lg() }, db)))
  eq(a["DP-1"].position, "0x0")
  eq(a["eDP-1"].position, "2560x0")
  eq(a["DP-2"].position, "4480x0", "the new monitor is right of the two that were arranged")
end)

test("what is saved about a monitor applies with no setup at all", function()
  local plan = require("systems.display.plan")
  local db = require("lib.layouts").empty()
  db.monitors[DELL] = { mode = "2560x1440@144", scale = 1.25 }
  local a = by_output(plan.modes(ctx_for({ laptop(), dell() }, db)))
  eq(a["DP-1"].mode, "2560x1440@144.000")
  eq(a["DP-1"].scale, 1.25)
  eq(a["DP-1"].position, "auto-right", "the position is the usual one")
  eq(a["eDP-1"].position, "auto")
end)

test("a saved mode is taken at the nearest listed refresh rate", function()
  local plan = require("systems.display.plan")
  local db = require("lib.layouts").empty()
  db.monitors[DELL] = { mode = "2560x1440@60" }
  local on_battery = by_output(plan.modes(ctx_for({ dell() }, db, false)))
  eq(on_battery["DP-1"].mode, "2560x1440@59.950", "60 Hz matches the listed 59.95")
  db.monitors[DELL] = { mode = "2560x1440" }
  eq(by_output(plan.modes(ctx_for({ dell() }, db)))["DP-1"].mode, "2560x1440@144.000", "no refresh: the highest")
end)

test("on battery a saved mode keeps its size and scale, at 60 Hz or below", function()
  local plan = require("systems.display.plan")
  local db = require("lib.layouts").empty()
  local function planned(modes, on_AC)
    return by_output(plan.modes(ctx_for({ monitor("DP-1", DELL, modes) }, db, on_AC)))["DP-1"]
  end

  db.monitors[DELL] = { mode = "1920x1080@144", scale = 1.25 }
  local modes = { mode(2560, 1440, 144), mode(2560, 1440, 60), mode(1920, 1080, 144), mode(1920, 1080, 60), mode(1920, 1080, 50) }
  eq(planned(modes, true).mode, "1920x1080@144.000", "AC: as saved")
  eq(planned(modes, false).mode, "1920x1080@60.000", "battery: the saved size, capped")
  eq(planned(modes, false).scale, 1.25)
  eq(planned({ mode(2560, 1440, 60), mode(1920, 1080, 144) }, false).mode, "2560x1440@60.000", "that size has nothing under the cap")
  eq(planned({ mode(1920, 1080, 144) }, false).mode, "1920x1080@144.000", "nothing at all under the cap: as saved")
end)

test("the refresh ceiling is reported for each monitor it holds for", function()
  local plan = require("systems.display.plan")
  local db = require("lib.layouts").empty()
  db.monitors[DELL] = { mode = "1920x1080@144" }
  local fast_only = monitor("DP-1", DELL, { mode(1920, 1080, 144) })

  local _, limits = plan.modes(ctx_for({ laptop(), fast_only }, db, false))
  eq(limits["eDP-1"], 60.01, "battery: held")
  eq(limits["DP-1"], nil, "a monitor that kept its faster mode is not limited")
  _, limits = plan.modes(ctx_for({ laptop(), fast_only }, db, true))
  eq(next(limits), nil, "AC: no limit")
  _, limits = plan.modes(ctx_for({ laptop(), dell(), lg() }, nil, false))
  eq(next(limits), nil, "nothing planned: no limit")
end)

test("a saved mode the monitor does not list falls back to the automatic one, and says so", function()
  local plan = require("systems.display.plan")
  local db = require("lib.layouts").empty()
  db.monitors[DELL] = { mode = "1234x567@60", scale = 1.5 }
  local a = by_output(plan.modes(ctx_for({ dell() }, db)))
  eq(a["DP-1"].mode, "2560x1440@144.000")
  eq(a["DP-1"].scale, 1.5, "the scale is still taken")
  assert(logged("saved mode is not offered"), "no warning")
end)

test("monitors that cannot be told apart by description are left to the usual behaviour", function()
  local plan = require("systems.display.plan")
  local db = db_with({ members = { "same" }, layout = { same = { position = "0,0" } } })
  local a = plan.modes(ctx_for({ monitor("eDP-1", "same", { mode(1920, 1080, 60) }), monitor("DP-1", "same", { mode(1920, 1080, 60) }) }, db))
  eq(a[1].position, "auto")
  eq(a[2].position, "auto-right")
  assert(logged("cannot be told apart"), "no warning")
end)

test("a problem in a saved setup is logged and the monitors are still placed", function()
  local plan = require("systems.display.plan")
  local db = db_with({ members = { DELL, LAPTOP }, layout = { [DELL] = { position = "right-of:" .. LAPTOP }, [LAPTOP] = { position = "right-of:" .. DELL } } })
  local a = plan.modes(ctx_for({ laptop(), dell() }, db))
  eq(#a, 2)
  assert(logged("saved arrangement has a problem"), "no warning")
end)

test("a monitor already where the setup puts it is not re-sent", function()
  local plan = require("systems.display.plan")
  local db = db_with({ members = { DELL, LAPTOP }, layout = { [DELL] = { position = "left-of:" .. LAPTOP } } })
  local function live(laptop_x, dell_x, dell_scale)
    return {
      laptop({ width = 1920, height = 1080, refresh_rate = 143.99899, scale = 1, position = { x = laptop_x, y = 0 } }),
      monitor("DP-1", DELL, { mode(2560, 1440, 144) }, { width = 2560, height = 1440, refresh_rate = 144, scale = dell_scale, position = { x = dell_x, y = 0 } }),
    }
  end
  eq(#plan.modes(ctx_for(live(2560, 0, 1), db)), 0, "both are in place")
  eq(#plan.modes(ctx_for(live(1920, 0, 1), db)), 1, "the laptop is not where it should be")
  eq(#plan.modes(ctx_for(live(2560, 0, 1.25), db)), 1, "the Dell has the wrong scale")
  db.monitors[DELL] = { scale = 1.25 }
  local ok = live(2560 - 2560 + 2048, 0, 1.25)
  ok[2].width, ok[2].height = 2560, 1440
  eq(#plan.modes(ctx_for(ok, db)), 0, "1.25 is 1.25 whatever the float noise")
  ok[2].scale = 1.2500001
  eq(#plan.modes(ctx_for(ok, db)), 0)
end)

-- the commands ---------------------------------------------------------------------------------------------

local function connected() return { laptop({ width = 1920, height = 1080, scale = 1, position = { x = 0, y = 0 } }), dell({ width = 2560, height = 1440, scale = 1, position = { x = 1920, y = 0 } }) } end

local function ctx2() return ctx_for(connected(), nil) end

test("set: a position by port name is saved by description, and the plan follows it", function()
  local edit = require("systems.display.edit")
  local layouts = require("lib.layouts")
  local db, problem, note = edit.set(ctx2(), layouts.empty(), "DP-1", { "position=left-of:eDP-1" })
  eq(problem, nil)
  assert(note:find("DP-1: position=left-of:eDP-1", 1, true), note)
  eq(db.setups[1].layout[DELL].position, "left-of:" .. LAPTOP)
  local a = by_output(require("systems.display.plan").modes(ctx_for(connected(), db)))
  eq(a["DP-1"].position, "0x0")
end)

test("set: several options at once", function()
  local edit = require("systems.display.edit")
  local db = edit.set(ctx2(), require("lib.layouts").empty(), "DP-1", { "mode=2560x1440@144", "scale=1.25", "rank=1", "position=right-of:eDP-1" })
  eq(db.monitors[DELL].mode, "2560x1440@144")
  eq(db.monitors[DELL].scale, 1.25)
  eq(db.setups[1].layout[DELL].rank, 1)
  eq(db.setups[1].layout[DELL].position, "right-of:" .. LAPTOP)
end)

test("set: auto clears what was set", function()
  local edit = require("systems.display.edit")
  local layouts = require("lib.layouts")
  local db = edit.set(ctx2(), layouts.empty(), "DP-1", { "mode=2560x1440@144", "scale=2", "position=left-of:eDP-1" })
  db = edit.set(ctx2(), db, "DP-1", { "mode=auto", "scale=auto", "position=auto" })
  eq(db.monitors[DELL], nil)
  eq(db.setups[1].layout[DELL].position, nil)
end)

test("set: wrong input is refused in words, and changes nothing", function()
  local edit = require("systems.display.edit")
  local layouts = require("lib.layouts")
  local empty = layouts.empty()
  local json = require("core.json")
  local before = json.encode(empty)
  local cases = {
    { "DP-9", { "scale=2" }, "no monitor named DP%-9 is connected %(connected: eDP%-1, DP%-1%)" },
    { "DP-1", {}, "nothing to set" },
    { "DP-1", { "color=red" }, "is not an option" },
    { "DP-1", { "scale=2", "scale=3" }, "scale is given twice" },
    { "DP-1", { "resolve=replace" }, "resolve= only means something with position=" },
    { "DP-1", { "scale=0" }, "scale must be" },
    { "DP-1", { "scale=big" }, "scale must be" },
    { "DP-1", { "scale=11" }, "scale must be" },
    { "DP-1", { "rank=0" }, "rank must be" },
    { "DP-1", { "rank=1.5" }, "rank must be" },
    { "DP-1", { "mode=big" }, "mode must look like" },
    { "DP-1", { "mode=1234x567@60" }, "does not offer 1234x567@60" },
    { "DP-1", { "position=sideways" }, "position must be" },
    { "DP-1", { "position=left-of:DP-7" }, "no monitor named DP%-7" },
    { "DP-1", { "position=left-of:DP-1" }, "relative to itself" },
  }
  for _, case in ipairs(cases) do
    local db, problem = edit.set(ctx2(), empty, case[1], case[2])
    eq(db, nil, table.concat(case[2], " "))
    eq(problem.kind, "invalid", table.concat(case[2], " "))
    assert(problem.message:find(case[3]), table.concat(case[2], " ") .. " -> " .. problem.message)
  end
  eq(json.encode(empty), before)
end)

local function three_connected()
  return {
    laptop({ width = 1920, height = 1080, scale = 1, position = { x = 0, y = 0 } }),
    dell({ width = 2560, height = 1440, scale = 1, position = { x = 1920, y = 0 } }),
    lg({ width = 3440, height = 1440, scale = 1, position = { x = 4480, y = 0 } }),
  }
end

test("set: a taken place is a conflict, in port names, with the ways out", function()
  local edit = require("systems.display.edit")
  local layouts = require("lib.layouts")
  local ctx3 = ctx_for(three_connected(), nil)
  local db = edit.set(ctx3, layouts.empty(), "DP-1", { "position=right-of:eDP-1" })
  local out, problem = edit.set(ctx3, db, "DP-2", { "position=right-of:eDP-1" })
  eq(out, nil)
  eq(problem.kind, "conflict")
  assert(problem.message:find("^conflict: DP%-1 already sits there, and DP%-2 wants it"), problem.message)
  assert(problem.message:find("resolve=replace: DP-2 takes it; DP-1 moves to the far right", 1, true), problem.message)
  assert(problem.message:find("resolve=insert: DP-2 takes it; DP-1 moves beside it (right-of:DP-2)", 1, true), problem.message)
  assert(problem.message:find("or choose another place", 1, true), problem.message)
end)

test("set: resolve=replace and resolve=insert settle it, and the plan shows how", function()
  local edit = require("systems.display.edit")
  local layouts = require("lib.layouts")
  local plan = require("systems.display.plan")
  local ctx3 = ctx_for(three_connected(), nil)
  local db = edit.set(ctx3, layouts.empty(), "DP-1", { "position=right-of:eDP-1" })

  local replaced = edit.set(ctx3, db, "DP-2", { "position=right-of:eDP-1", "resolve=replace" })
  local a = by_output(plan.modes(ctx_for(three_connected(), replaced)))
  eq(a["DP-2"].position, "1920x0")
  eq(a["DP-1"].position, "5360x0", "the Dell went to the far right")

  local inserted = edit.set(ctx3, db, "DP-2", { "position=right-of:eDP-1", "resolve=insert" })
  a = by_output(plan.modes(ctx_for(three_connected(), inserted)))
  eq(a["DP-2"].position, "1920x0")
  eq(a["DP-1"].position, "5360x0", "the Dell is right beside the LG")
end)

test("set: a bad resolve is refused", function()
  local edit = require("systems.display.edit")
  local layouts = require("lib.layouts")
  local ctx3 = ctx_for(three_connected(), nil)
  local db = edit.set(ctx3, layouts.empty(), "DP-1", { "position=right-of:eDP-1" })
  local out, problem = edit.set(ctx3, db, "DP-2", { "position=right-of:eDP-1", "resolve=maybe" })
  eq(out, nil)
  eq(problem.kind, "invalid")
end)

test("save: the layout as it is now, relative where monitors touch", function()
  local edit = require("systems.display.edit")
  local db, problem, note = edit.save(ctx2(), require("lib.layouts").empty())
  eq(problem, nil)
  eq(db.setups[1].layout[DELL].position, "right-of:" .. LAPTOP)
  eq(db.setups[1].layout[DELL].rank, 2)
  assert(note:find("eDP-1 0,0, DP-1 right-of:eDP-1", 1, true), note)
  -- and it does not change what the plan does for them
  local a = by_output(require("systems.display.plan").modes(ctx_for(connected(), db)))
  eq(a["DP-1"].position, "1920x0")
end)

test("save: refuses when a position is not known yet, or nothing is connected", function()
  local edit = require("systems.display.edit")
  local layouts = require("lib.layouts")
  local ctx = ctx_for({ laptop(), dell() }, nil)
  local db, problem = edit.save(ctx, layouts.empty())
  eq(db, nil)
  assert(problem.message:find("no known position"), problem.message)
  db, problem = edit.save(ctx_for({}, nil), layouts.empty())
  eq(db, nil)
  assert(problem.message:find("no monitors"), problem.message)
end)

test("reset: forgets the setup for these monitors, or one monitor's mode and scale", function()
  local edit = require("systems.display.edit")
  local layouts = require("lib.layouts")
  local db = edit.set(ctx2(), layouts.empty(), "DP-1", { "scale=2", "position=left-of:eDP-1" })

  local out, problem = edit.reset(ctx2(), db, "DP-1")
  eq(problem, nil)
  eq(out.monitors[DELL], nil)
  eq(#out.setups, 1, "the arrangement stays")

  out, problem = edit.reset(ctx2(), db, "setup")
  eq(problem, nil)
  eq(#out.setups, 0)
  eq(out.monitors[DELL].scale, 2, "what is true of the screen stays")
  eq(#db.setups, 1, "the original is untouched")

  local none, p2 = edit.reset(ctx2(), layouts.empty(), "setup")
  eq(none, nil)
  assert(p2.message:find("nothing is saved"), p2.message)
  none, p2 = edit.reset(ctx2(), layouts.empty(), "DP-1")
  assert(p2.message:find("no saved mode or scale"), p2.message)
  none, p2 = edit.reset(ctx2(), layouts.empty(), "DP-9")
  assert(p2.message:find("setup or a monitor name"), p2.message)
end)

test("set and save refuse monitors that cannot be told apart", function()
  local edit = require("systems.display.edit")
  local layouts = require("lib.layouts")
  local twins = ctx_for({ monitor("eDP-1", "same", { mode(1920, 1080, 60) }, { width = 1920, height = 1080, position = { x = 0, y = 0 } }), monitor("DP-1", "same", { mode(1920, 1080, 60) }, { width = 1920, height = 1080, position = { x = 1920, y = 0 } }) }, nil)
  local db, problem = edit.set(twins, layouts.empty(), "DP-1", { "scale=2" })
  eq(db, nil)
  assert(problem.message:find("cannot be told apart"), problem.message)
  db, problem = edit.save(twins, layouts.empty())
  eq(db, nil)
  assert(problem.message:find("cannot be told apart"), problem.message)
end)

-- monitors that report no description ------------------------------------------------------

local function bare(name, modes, live) return monitor(name, "", modes, live) end

test("a monitor with no description is known by its port", function()
  local ctx = require("ctx").read({ policy = {}, monitors = { laptop(), bare("HEADLESS-1", { mode(1920, 1080, 60) }) } })
  eq(ctx.monitors[1].key, LAPTOP, "a real monitor keeps its description")
  eq(ctx.monitors[2].key, "port:HEADLESS-1")
  eq(ctx.monitors[2].description, "", "and the description is still as reported")
end)

test("saved arrangements work for a monitor with no description, under its port", function()
  local edit = require("systems.display.edit")
  local layouts = require("lib.layouts")
  local plan = require("systems.display.plan")
  local function pair()
    return {
      laptop({ width = 1920, height = 1080, scale = 1, position = { x = 0, y = 0 } }),
      bare("HEADLESS-1", { mode(1920, 1080, 60) }, { width = 1920, height = 1080, scale = 1, position = { x = 1920, y = 0 } }),
    }
  end
  local ctx = ctx_for(pair(), nil)
  local db, problem = edit.set(ctx, layouts.empty(), "HEADLESS-1", { "position=left-of:eDP-1" })
  eq(problem, nil)
  eq(db.setups[1].layout["port:HEADLESS-1"].position, "left-of:" .. LAPTOP)
  local a = by_output(plan.modes(ctx_for(pair(), db)))
  eq(a["HEADLESS-1"].position, "0x0")
  eq(a["eDP-1"].position, "1920x0")

  -- and a reference to it from a real monitor
  db = edit.set(ctx, layouts.empty(), "eDP-1", { "position=right-of:HEADLESS-1" })
  eq(db.setups[1].layout[LAPTOP].position, "right-of:port:HEADLESS-1")
  a = by_output(plan.modes(ctx_for(pair(), db)))
  eq(a["eDP-1"].position, "1920x0")

  -- save and reset
  db = edit.save(ctx, layouts.empty())
  eq(db.setups[1].layout["port:HEADLESS-1"].position, "right-of:" .. LAPTOP)
  local _, p2, note = edit.save(ctx, layouts.empty())
  eq(p2, nil)
  assert(note:find("HEADLESS-1 right-of:eDP-1", 1, true), note)
  local out, p3 = edit.reset(ctx, db, "setup")
  eq(p3, nil)
  eq(#out.setups, 0)
end)

test("two monitors with the same description are still refused, and a bare one next to a real one is fine", function()
  local edit = require("systems.display.edit")
  local layouts = require("lib.layouts")
  local twins = ctx_for({ monitor("DP-1", "same", { mode(1920, 1080, 60) }, { width = 1920, height = 1080, position = { x = 0, y = 0 } }), monitor("DP-2", "same", { mode(1920, 1080, 60) }, { width = 1920, height = 1080, position = { x = 1920, y = 0 } }) }, nil)
  local db, problem = edit.set(twins, layouts.empty(), "DP-1", { "scale=2" })
  eq(db, nil)
  assert(problem.message:find("cannot be told apart"), problem.message)
  local mixed = ctx_for({ laptop(), bare("HEADLESS-1", { mode(1920, 1080, 60) }), bare("HEADLESS-2", { mode(1920, 1080, 60) }) }, nil)
  eq(select(2, edit.set(mixed, layouts.empty(), "HEADLESS-1", { "scale=2" })), nil, "two bare monitors have different ports, so different keys")
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
