-- Tests for lib/automation.lua: the pause switches and their state file.
-- Run from the repo root:
--   lua modules/hyprland/tests/automation_test.lua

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

local function list(t)
  return table.concat(t, ",")
end

--- A fresh world: modules reloaded, a temporary state directory, a clock we move.
local function world()
  for name in pairs(package.loaded) do
    if not BASE[name] then
      package.loaded[name] = nil
    end
  end
  local dir = os.tmpname()
  os.remove(dir)
  os.execute("mkdir -p '" .. dir .. "'")

  local ops = require("core.ops")
  ops.reset()
  local lines = {}
  ops.configure({
    state_dir = dir,
    read_rules = function() return "" end,
    sink = function(line) lines[#lines + 1] = line end,
    notify = function() end,
    now = function() return "T" end,
  })

  local clock = { now = 1000000 }
  local automation = require("lib.automation")
  automation.clock = function() return clock.now end
  return automation, clock, dir, lines, require("core.state")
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

-- durations -------------------------------------------------------------------------

test("durations: the shapes aos hypr logs --since takes", function()
  local automation = world()
  eq(automation.parse_duration("90s"), 90)
  eq(automation.parse_duration("30m"), 1800)
  eq(automation.parse_duration("2h"), 7200)
  eq(automation.parse_duration("1d"), 86400)
  eq(automation.parse_duration("7d"), 604800, "the longest")
end)

test("durations: anything else is refused with a reason", function()
  local automation = world()
  for _, text in ipairs({ "", "30", "m", "-5m", "1.5h", "2 h", "1w", "0m", "0s", "8d", "999999d", "30M", "h2", "30m5" }) do
    local seconds, err = automation.parse_duration(text)
    eq(seconds, nil, "accepted [" .. text .. "]")
    assert(err and err ~= "", "no reason for [" .. text .. "]")
  end
  assert(select(2, world().parse_duration("8d")):find("at most 7d"))
end)

test("resolve: all, or one system, or an error naming the choices", function()
  local automation = world()
  eq(list(automation.resolve("all")), "brightness,power")
  eq(list(automation.resolve("power")), "power")
  local ok, err = pcall(automation.resolve, "display")
  eq(ok, false)
  assert(tostring(err):find("brightness, power or all"), tostring(err))
end)

-- pausing -----------------------------------------------------------------------------

test("nothing is paused to begin with", function()
  local automation = world()
  eq(automation.is_paused("brightness"), false)
  eq(automation.is_paused("power"), false)
end)

test("pause without a time lasts until resumed", function()
  local automation, clock = world()
  automation.pause({ "brightness" })
  clock.now = clock.now + 365 * 86400
  local paused, ends = automation.is_paused("brightness")
  eq(paused, true, "a year later")
  eq(ends, nil)
  eq(automation.is_paused("power"), false, "the other system is not paused")
end)

test("a timed pause ends by itself", function()
  local automation, clock = world()
  automation.pause({ "power" }, 1800)
  local paused, ends = automation.is_paused("power")
  eq(paused, true)
  eq(ends, 1000000 + 1800)
  clock.now = clock.now + 1799
  eq(automation.is_paused("power"), true, "one second before")
  clock.now = clock.now + 1
  eq(automation.is_paused("power"), false, "at the time, with expire not yet called")
end)

test("pausing again changes the time", function()
  local automation, clock = world()
  automation.pause({ "power" }, 600)
  clock.now = clock.now + 100
  automation.pause({ "power" }, 3600)
  eq(select(2, automation.is_paused("power")), clock.now + 3600)
  automation.pause({ "power" })
  eq(select(2, automation.is_paused("power")), nil, "no time: until resumed")
end)

test("resume reports what was paused, and only that", function()
  local automation = world()
  automation.pause({ "brightness" })
  eq(list(automation.resume({ "brightness", "power" })), "brightness")
  eq(automation.is_paused("brightness"), false)
  eq(list(automation.resume({ "brightness" })), "", "resuming what is not paused")
end)

test("expire clears the pauses whose time has come, and tells which", function()
  local automation, clock = world()
  automation.pause({ "brightness" }, 60)
  automation.pause({ "power" }, 600)
  eq(list(automation.expire()), "", "too early")
  clock.now = clock.now + 61
  eq(list(automation.expire()), "brightness")
  eq(automation.is_paused("power"), true)
  eq(list(automation.expire()), "", "only once")
  clock.now = clock.now + 1000
  eq(list(automation.expire()), "power")
end)

test("expire leaves a pause with no end alone", function()
  local automation, clock = world()
  automation.pause({ "brightness" })
  clock.now = clock.now + 10 * 365 * 86400
  eq(list(automation.expire()), "")
  eq(automation.is_paused("brightness"), true)
end)

test("next_expiry: the soonest timed pause, never less than a second", function()
  local automation, clock = world()
  eq(automation.next_expiry(), nil, "nothing paused")
  automation.pause({ "brightness" })
  eq(automation.next_expiry(), nil, "paused with no end")
  automation.pause({ "power" }, 600)
  eq(automation.next_expiry(), 600)
  automation.pause({ "brightness" }, 120)
  eq(automation.next_expiry(), 120)
  clock.now = clock.now + 119
  eq(automation.next_expiry(), 1)
  clock.now = clock.now + 500
  eq(automation.next_expiry(), 1, "overdue: as soon as possible")
end)

-- the state file -------------------------------------------------------------------------

test("the file shows both systems, paused or not, for a button to read", function()
  local automation, _, _, _, state = world()
  automation.pause({ "power" }, 600)
  local file = state.read("automation.json")
  eq(file.brightness.paused, false)
  eq(file.power.paused, true)
  eq(file.power["until"], 1000600)
  eq(file.power.since, 1000000)
  automation.resume({ "power" })
  file = state.read("automation.json")
  eq(file.power.paused, false)
  eq(file.power["until"], nil)
end)

test("a pause survives a reload: load reads what was written", function()
  local automation, clock, dir = world()
  automation.pause({ "brightness" })
  automation.pause({ "power" }, 3600)

  -- a reload: new Lua state, same state directory and the same moment
  local again = world()
  -- world() made a new directory; point it at the old one instead
  require("core.ops").configure({ state_dir = dir })
  again.clock = function() return clock.now + 10 end
  eq(list(again.load()), "")
  eq(again.is_paused("brightness"), true)
  eq(again.is_paused("power"), true)
  eq(select(2, again.is_paused("power")), 1000000 + 3600, "keeps its time")
  eq(select(2, again.is_paused("brightness")), nil)
end)

test("load: a pause that ran out while nothing was running is dropped and reported", function()
  local automation, clock, dir, _, state = world()
  automation.pause({ "brightness" }, 60)
  automation.pause({ "power" }, 7200)
  clock.now = clock.now + 3600
  automation.reset()
  automation.clock = function() return clock.now end
  eq(list(automation.load()), "brightness")
  eq(automation.is_paused("brightness"), false)
  eq(automation.is_paused("power"), true)
  eq(state.read("automation.json").brightness.paused, false, "the file is rewritten to match")
end)

test("load: no file means nothing paused, and the file is created", function()
  local automation, _, _, _, state = world()
  eq(list(automation.load()), "")
  eq(state.read("automation.json").brightness.paused, false)
end)

test("load: a broken file is ignored whole, said so in the log, and replaced", function()
  local automation, _, dir, lines, state = world()
  local file = io.open(dir .. "/automation.json", "w")
  file:write('{"brightness": {"paused": tru')
  file:close()
  eq(list(automation.load()), "")
  eq(automation.is_paused("brightness"), false)
  local said = table.concat(lines, "\n")
  assert(said:find('"level":"warn"') and said:find("automation.json ignored"), said)
  eq(state.read("automation.json").brightness.paused, false, "rewritten valid")
end)

test("load: a file with the wrong shape is ignored, whichever field is wrong", function()
  local cases = {
    '{"brightness":{"paused":"yes"}}',
    '{"brightness":true}',
    '{"power":{"paused":true,"until":"soon"}}',
    '{"power":{"paused":true,"since":[1]}}',
    '[1,2]',
    '42',
  }
  for _, text in ipairs(cases) do
    local automation, _, dir, lines = world()
    local file = io.open(dir .. "/automation.json", "w")
    file:write(text)
    file:close()
    automation.load()
    eq(automation.is_paused("brightness"), false, "brightness with " .. text)
    eq(automation.is_paused("power"), false, "power with " .. text)
    assert(table.concat(lines, "\n"):find("ignored"), "not reported: " .. text)
  end
end)

test("load: other keys in the file do no harm, and a pause without since gets one", function()
  local automation, clock, dir, lines = world()
  local file = io.open(dir .. "/automation.json", "w")
  file:write('{"note":"hello","power":{"paused":true},"brightness":{"paused":false,"extra":1}}')
  file:close()
  automation.load()
  eq(automation.is_paused("power"), true)
  eq(automation.is_paused("brightness"), false)
  eq(automation.snapshot().power.since, clock.now)
  eq(#lines, 0, "nothing to complain about")
end)

test("a state directory that cannot be written is reported, not raised", function()
  local automation, _, _, lines = world()
  require("core.ops").configure({ state_dir = "/proc/nonexistent/dir" })
  automation.pause({ "brightness" })
  eq(automation.is_paused("brightness"), true, "still paused in memory")
  assert(table.concat(lines, "\n"):find("could not write"), table.concat(lines, "\n"))
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
