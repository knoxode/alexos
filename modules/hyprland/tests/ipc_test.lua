-- Tests for core/ipc.lua and its entry points in events. Run from the repo root:
--   lua modules/hyprland/tests/ipc_test.lua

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
  for module in pairs(package.loaded) do
    if not BASE[module] then
      package.loaded[module] = nil
    end
  end
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL " .. name .. "\n     " .. tostring(err))
  end
end

--- Fresh ops (captured log, no debug rules) and a fresh ipc.
local function fresh()
  local ops = require("core.ops")
  ops.reset()
  local lines, notices = {}, {}
  ops.configure({
    read_rules = function() return "" end,
    sink = function(line) lines[#lines + 1] = line end,
    notify = function(text) notices[#notices + 1] = text end,
    now = function() return "T" end,
  })
  local ipc = require("core.ipc")
  ipc.reset()
  return ipc, ops, lines, notices
end

local function raises(fn, ...)
  local ok, err = pcall(fn, ...)
  eq(ok, false, "expected an error")
  return tostring(err)
end

test("call runs the handler with its arguments and returns true", function()
  local ipc = fresh()
  local got
  ipc.register("thing.do", { description = "d", args = { { name = "x" }, { name = "y" } }, run = function(...) got = { ... } end })
  eq(ipc.call("thing.do", "a", "b"), true)
  eq(got[1], "a")
  eq(got[2], "b")
end)

test("an unknown name is an error that lists the known names", function()
  local ipc = fresh()
  ipc.register("b.one", { description = "d", run = function() end })
  ipc.register("a.two", { description = "d", run = function() end })
  local err = raises(ipc.call, "nope")
  assert(err:find('unknown call "nope"'), err)
  assert(err:find("a.two, b.one", 1, true), "known names sorted: " .. err)
end)

test("a handler is not run when the call is rejected", function()
  local ipc = fresh()
  local ran = false
  ipc.register("x", { description = "d", args = { { name = "s", choices = { "ac", "battery" } } }, run = function() ran = true end })
  raises(ipc.call, "x", "nuclear")
  raises(ipc.call, "x")
  raises(ipc.call, "x", "ac", "extra")
  eq(ran, false, "handler ran on a rejected call")
end)

test("choices are enforced and the message says what was allowed", function()
  local ipc = fresh()
  ipc.register("power.source", { description = "d", args = { { name = "source", choices = { "ac", "battery" } } }, run = function() end })
  local err = raises(ipc.call, "power.source", "solar")
  assert(err:find("ac, battery", 1, true) and err:find('"solar"', 1, true), err)
end)

test("the wrong number of arguments says how many are taken", function()
  local ipc = fresh()
  ipc.register("x", { description = "d", args = { { name = "one" } }, run = function() end })
  assert(raises(ipc.call, "x"):find("takes 1 argument"), "too few")
  assert(raises(ipc.call, "x", "a", "b"):find("takes 1 argument"), "too many")
end)

test("a non-string argument is rejected", function()
  local ipc = fresh()
  ipc.register("x", { description = "d", args = { { name = "one" } }, run = function() end })
  assert(raises(ipc.call, "x", 42):find("must be a string"))
end)

test("a non-string name is rejected cleanly", function()
  local ipc = fresh()
  assert(raises(ipc.call, nil):find("unknown call"))
  assert(raises(ipc.call, {}):find("unknown call"))
end)

test("registering a bad name or an incomplete spec fails loudly", function()
  local ipc = fresh()
  assert(raises(ipc.register, "Bad Name", { description = "d", run = function() end }):find("bad name"))
  assert(raises(ipc.register, "ok", { run = function() end }):find("description"))
  assert(raises(ipc.register, "ok", { description = "d" }):find("needs run"))
end)

test("registering a name again replaces it (a reload must not fail)", function()
  local ipc = fresh()
  local which
  ipc.register("x", { description = "first", run = function() which = "first" end })
  ipc.register("x", { description = "second", run = function() which = "second" end })
  ipc.call("x")
  eq(which, "second")
  eq(#ipc.names(), 1, "listed once")
end)

test("a call is logged under ipc.<name>, with its arguments", function()
  local ipc, _, lines = fresh()
  ipc.register("power.source", { description = "d", args = { { name = "s" } }, run = function() end })
  ipc.call("power.source", "ac")
  eq(#lines, 1)
  assert(lines[1]:find('"path":"ipc.power.source"', 1, true), lines[1])
  assert(lines[1]:find('"msg":"called"', 1, true), lines[1])
  assert(lines[1]:find('"ac"', 1, true), "arguments logged: " .. lines[1])
end)

test("work done by a handler nests under the call in the log path", function()
  local ipc, ops, lines = fresh()
  local inner = ops.op("events.inner", function()
    ops.info("deep")
  end)
  ipc.register("x", { description = "d", run = function() inner() end })
  ipc.call("x")
  assert(lines[#lines]:find('"path":"ipc.x>events.inner"', 1, true), lines[#lines])
end)

test("a handler that fails is logged once with a notification, and the call does not raise", function()
  local ipc, _, lines, notices = fresh()
  ipc.register("x", { description = "d", run = function() error("boom") end })
  local ok = pcall(ipc.call, "x")
  eq(ok, true, "the failure is the operation's to report, not the caller's")
  eq(#notices, 1)
  local errors = 0
  for _, line in ipairs(lines) do
    if line:find('"level":"error"', 1, true) then errors = errors + 1 end
  end
  eq(errors, 1, "logged once")
end)

test("the registry holds descriptions, argument names and choices", function()
  local ipc = fresh()
  ipc.register("power.source", { description = "The source changed", args = { { name = "source", choices = { "ac", "battery" } } }, run = function() end })
  ipc.register("ping", { description = "Pong", run = function() end })
  local registry = ipc.registry()
  eq(registry["power.source"].description, "The source changed")
  eq(registry["power.source"].args[1].name, "source")
  eq(registry["power.source"].args[1].choices[2], "battery")
  eq(#registry["ping"].args, 0)
end)

test("publish writes the registry as JSON and leaves no temp file", function()
  local ipc = fresh()
  ipc.register("ping", { description = "Pong", run = function() end })
  local dir = io.popen("mktemp -d"):read("l")
  eq(ipc.publish(dir .. "/ipc.json"), true)
  local file = assert(io.open(dir .. "/ipc.json"))
  local text = file:read("a")
  file:close()
  assert(text:find('"ping"', 1, true) and text:find("Pong", 1, true), text)
  eq(io.open(dir .. "/ipc.json.tmp"), nil, "temp file removed")
end)

test("publish into a directory that does not exist yet creates it", function()
  local ipc = fresh()
  ipc.register("ping", { description = "Pong", run = function() end })
  local dir = io.popen("mktemp -d"):read("l") .. "/new/state"
  eq(ipc.publish(dir .. "/ipc.json"), true)
end)

test("install defines the one global the caller reaches", function()
  local ipc = fresh()
  _G.AosIpc = nil
  ipc.install()
  eq(_G.AosIpc, ipc.call)
end)

-- through the real events module ------------------------------------------------------

local function with_events(power, scenario)
  for module in pairs(package.loaded) do
    if not BASE[module] then
      package.loaded[module] = nil
    end
  end
  package.preload["host"] = function()
    return { hostname = "t", latitude = 0, longitude = 0, policy = { dynamic_monitors = true } }
  end
  package.preload["lib.sun"] = function()
    return { times = function() return nil end, effective = function() return nil, nil end }
  end
  package.preload["lib.power"] = function()
    return { is_on_AC = function() return power end }
  end

  local counts, cmds = {}, {}
  _G.hl = {
    on = function() end,
    timer = function() end,
    get_monitors = function()
      return { {
        name = "eDP-1", description = "panel", focused = true,
        available_modes = { { width = 1920, height = 1080, refresh_rate = 60 } },
        active_workspace = { name = "1", windows = 1 },
      } }
    end,
    monitor = function() counts.monitor = (counts.monitor or 0) + 1 end,
    exec_cmd = function(command) cmds[#cmds + 1] = command end,
    workspace_rule = function() counts.workspace_rule = (counts.workspace_rule or 0) + 1 end,
    bind = function() end,
    dsp = (function()
      -- Any dispatcher path (hl.dsp.window.move, ...) is callable and returns a table.
      local function any()
        return setmetatable({}, { __index = function() return any() end, __call = function() return {} end })
      end
      return any()
    end)(),
    define_submap = function(_, fn) fn() end,
    dispatch = function() end,
    config = function() end,
    notification = { create = function() end },
    get_active_monitor = function() return nil end,
    get_active_workspace = function() return nil end,
  }

  local ops = require("core.ops")
  ops.reset()
  ops.configure({ read_rules = function() return "" end, sink = function() end, notify = function() end, now = function() return "T" end })
  local events = require("events")
  events.register()
  local ipc = require("core.ipc")
  scenario(ipc, counts, cmds)
end

test("the real entry points are registered", function()
  with_events(true, function(ipc)
    local names = table.concat(ipc.names(), ",")
    eq(names, "automation.pause,automation.resume,monitors.refresh,monitors.reset,monitors.save,monitors.set,ping,power.source")
  end)
end)

local function profiles(cmds)
  local out = {}
  for _, command in ipairs(cmds) do
    local profile = command:match("^powerprofilesctl set (.+)$")
    if profile then
      out[#out + 1] = profile
    end
  end
  return out
end

test("power.source battery selects power-saver, ac selects performance", function()
  with_events(true, function(ipc, _, cmds)
    ipc.call("power.source", "battery")
    local after_battery = profiles(cmds)
    eq(after_battery[#after_battery], "power-saver")

    ipc.call("power.source", "ac")
    local after_ac = profiles(cmds)
    eq(after_ac[#after_ac], "performance")
  end)
end)

test("the old hook globals still work and go through the same entry point", function()
  with_events(true, function(_, _, cmds)
    OnBatteryHook()
    eq(profiles(cmds)[#profiles(cmds)], "power-saver")
    OnACHook()
    eq(profiles(cmds)[#profiles(cmds)], "performance")
  end)
end)

test("monitors.refresh re-plans (monitor rules are applied again)", function()
  with_events(true, function(ipc, counts)
    local before = counts.monitor or 0
    ipc.call("monitors.refresh")
    assert((counts.monitor or 0) > before, "monitors were configured again")
  end)
end)

-- optional arguments and validation -------------------------------------------------

test("optional trailing arguments: either count is accepted, others are not", function()
  local ipc = fresh()
  local seen
  ipc.register("x", {
    description = "d",
    args = { { name = "what", choices = { "a", "b" } }, { name = "how long", optional = true } },
    run = function(...) seen = table.pack(...) end,
  })
  ipc.call("x", "a")
  eq(seen.n, 1)
  ipc.call("x", "b", "30m")
  eq(seen.n, 2)
  eq(seen[2], "30m")
  local err = raises(ipc.call, "x")
  assert(err:find("1 to 2 argument"), err)
  assert(err:find("<what> [how long]", 1, true), err)
  raises(ipc.call, "x", "a", "b", "c")
  assert(raises(ipc.call, "x", "z", "30m"):find("must be one of a, b"), "choices still checked")
end)

test("a required argument cannot follow an optional one", function()
  local ipc = fresh()
  local err = raises(ipc.register, "x", {
    description = "d",
    args = { { name = "a", optional = true }, { name = "b" } },
    run = function() end,
  })
  assert(err:find("cannot follow an optional"), err)
end)

test("validate: a reason is raised to the caller before the handler runs", function()
  local ipc = fresh()
  local ran = false
  ipc.register("x", {
    description = "d",
    args = { { name = "n" } },
    validate = function(n) if n == "bad" then return "n is bad" end end,
    run = function() ran = true end,
  })
  eq(select(2, pcall(ipc.call, "x", "bad")), "ipc: x: n is bad")
  eq(ran, false)
  ipc.call("x", "fine")
  eq(ran, true)
end)

test("the registry says which arguments are optional", function()
  local ipc = fresh()
  ipc.register("x", { description = "d", args = { { name = "a" }, { name = "b", optional = true } }, run = function() end })
  local registry = ipc.registry()
  eq(registry.x.args[1].optional, nil)
  eq(registry.x.args[2].optional, true)
end)

test("a last argument that repeats takes any number, and each is still checked", function()
  local ipc = fresh()
  local seen
  ipc.register("x", {
    description = "d",
    args = { { name = "first" }, { name = "more", optional = true, rest = true } },
    run = function(...) seen = table.pack(...) end,
  })
  ipc.call("x", "a")
  eq(seen.n, 1)
  ipc.call("x", "a", "b", "c", "d", "e")
  eq(seen.n, 5)
  assert(raises(ipc.call, "x"):find("at least 1 argument"), "needs the first")
  local registry = ipc.registry()
  eq(registry.x.args[2].rest, true)

  local checked = fresh()
  checked.register("y", { description = "d", args = { { name = "w", choices = { "p", "q" }, rest = true } }, run = function() end })
  checked.call("y", "p", "q", "p")
  assert(raises(checked.call, "y", "p", "z"):find("must be one of p, q"), "every repeat is checked against the choices")
end)

test("only the last argument can repeat", function()
  local ipc = fresh()
  local err = raises(ipc.register, "x", { description = "d", args = { { name = "a", rest = true }, { name = "b" } }, run = function() end })
  assert(err:find("only the last argument can repeat"), err)
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
