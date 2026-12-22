-- Tests for core/pipeline.lua, systems/workspaces/apply.lua and
-- systems/workspaces/init.lua. Run from the repo root:
--   lua modules/hyprland/tests/pipeline_test.lua

package.path = "modules/hyprland/lua/?.lua;modules/hyprland/lua/?/init.lua;" .. package.path

local ops = require("core.ops")
local pipeline = require("core.pipeline")
local rules = require("core.rules")
local ctx_mod = require("ctx")

local passed, failed = 0, 0

local function eq(actual, expected, what)
  if actual ~= expected then
    error(string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
  end
end

--- Fresh state, a debug file, and captured log lines.
local function setup(debug_file)
  ops.reset()
  pipeline.invalidate()
  package.loaded["systems.workspaces.apply"] = nil
  package.loaded["systems.workspaces"] = nil
  local lines = {}
  ops.configure({
    read_rules = function()
      return debug_file or ""
    end,
    sink = function(line)
      lines[#lines + 1] = line
    end,
    notify = function() end,
    now = function()
      return "T"
    end,
  })
  return lines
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

local RULE = { kind = "rule", workspace = "1", monitor = "eDP-1", default = true }
local BIND = { kind = "bind", key = 1, workspace = 1 }
local FOCUS = { kind = "focus", workspace = "6", reason = "repair" }

--- An operation named like a system's apply, running pipeline.run.
local function runner(system, apply, name)
  return ops.op(name or (system .. ".apply"), function(actions)
    return pipeline.run(system, actions, apply, { stateful = { rule = true, bind = true } })
  end)
end

-- debug file parsing of the new words ---------------------------------------

test("pipeline: a stateful kind with a time limit is re-applied once the limit has passed", function()
  setup()
  local now = 0
  pipeline.clock = function() return now end
  local applied = {}
  local function run(actions)
    return pipeline.run("timed", actions, function(a) applied[#applied + 1] = #a end, { stateful = { level = 60, rule = true } })
  end
  local level = { { kind = "level", value = 5 } }

  eq(run(level).applied, 1, "first time")
  now = 30
  local again = run(level)
  eq(again.unchanged, 1, "within the limit")
  eq(again.applied, 0, "within the limit, nothing applied")
  now = 59
  eq(run(level).unchanged, 1, "an unchanged repeat does not extend the window")
  now = 60
  eq(run(level).applied, 1, "at the limit it is applied again")
  now = 61
  eq(run(level).unchanged, 1, "and that starts a new window")
  now = 62
  eq(run({ { kind = "level", value = 6 } }).applied, 1, "a different value is applied at once")

  -- An unchanged timed kind must not be refreshed because something else in the
  -- same plan was applied: that would let the window slide for ever.
  pipeline.invalidate()
  now = 1000
  run(level)
  now = 1030
  local mixed = run({ { kind = "level", value = 5 }, { kind = "rule", id = 9 } })
  eq(mixed.unchanged, 1, "the level is unchanged")
  eq(mixed.applied, 1, "the rule is applied")
  now = 1061
  eq(run(level).applied, 1, "the level window still ends 60 s after it was sent")

  -- a kind marked true never expires
  local rule = { { kind = "rule", id = 1 } }
  eq(run(rule).applied, 1)
  now = 100000
  eq(run(rule).unchanged, 1, "true means until invalidated")

  pipeline.invalidate()
  eq(run(level).applied, 1, "invalidate forgets the time limit too")
  pipeline.clock = os.time
end)

test("rules: dryrun, live and skip= parse; unknown words are problems", function()
  local parsed, problems = rules.parse("a.* dryrun\nb.* debug live\nc.* skip=bind,focus\nd.* nonsense\ne.* debug debug\nf.*")
  eq(#parsed, 3, "good rules")
  eq(#problems, 3, "problems")
  eq(parsed[1].dryrun, true)
  eq(parsed[2].dryrun, false)
  eq(parsed[2].level, rules.LEVELS.debug)
  eq(parsed[3].skip.bind, true)
  eq(parsed[3].skip.focus, true)
  local d, s = rules.modifiers_for(parsed, "a.x")
  eq(d, true)
  eq(s, nil)
  eq(rules.level_for(parsed, "a.x"), nil, "a modifier-only rule sets no level")
end)

-- pipeline -------------------------------------------------------------------

test("pipeline: applies the plan in order and reports counts", function()
  setup()
  local got
  local result = runner("t", function(a)
    got = a
  end)({ RULE, BIND, FOCUS })
  eq(#got, 3)
  eq(got[1].kind, "rule")
  eq(got[3].kind, "focus")
  eq(result.applied, 3)
  eq(result.unchanged, 0)
end)

test("pipeline: logs the whole plan at debug, only when enabled", function()
  local lines = setup("t.apply debug")
  runner("t", function() end)({ RULE })
  local plan_line
  for _, l in ipairs(lines) do
    if l:find('"msg":"plan"') then
      plan_line = l
    end
  end
  assert(plan_line, "no plan record")
  assert(plan_line:find('"workspace":"1"'), plan_line)
  assert(plan_line:find('"path":"t.apply"'), plan_line)

  lines = setup("")
  runner("t", function() end)({ RULE })
  eq(#lines, 0, "silent by default")
end)

test("pipeline: identical state is not applied twice; a change applies the whole kind", function()
  setup()
  local calls = {}
  local run = runner("t", function(a)
    calls[#calls + 1] = a
  end)

  run({ RULE, BIND })
  local second = run({ RULE, BIND })
  eq(#calls, 1, "second identical plan applied nothing")
  eq(second.unchanged, 2)
  eq(second.applied, 0)

  local changed = { kind = "rule", workspace = "2", monitor = "eDP-1" }
  run({ RULE, changed, BIND })
  eq(#calls, 2)
  eq(#calls[2], 2, "both rules re-applied, binds still unchanged")
  eq(calls[2][1].kind, "rule")
  eq(calls[2][2].kind, "rule")
end)

test("pipeline: focus actions are events and always run", function()
  setup()
  local n = 0
  local run = runner("t", function(a)
    n = n + #a
  end)
  run({ FOCUS })
  run({ FOCUS })
  eq(n, 2)
end)

test("pipeline: systems do not share what was last applied", function()
  setup()
  local a, b = 0, 0
  runner("one", function() a = a + 1 end)({ RULE })
  runner("two", function() b = b + 1 end, "two.apply")({ RULE })
  eq(a, 1)
  eq(b, 1)
end)

test("pipeline: invalidate forces a re-apply (config reload)", function()
  setup()
  local n = 0
  local run = runner("t", function() n = n + 1 end)
  run({ RULE })
  run({ RULE })
  eq(n, 1)
  pipeline.invalidate("t")
  run({ RULE })
  eq(n, 2)
end)

test("pipeline: a failing apply is not remembered, so the next run retries", function()
  setup()
  local n, fail = 0, true
  local run = runner("t", function()
    n = n + 1
    if fail then
      error("hyprland said no")
    end
  end)
  run({ RULE }) -- error is caught and logged by the op
  fail = false
  run({ RULE })
  eq(n, 2, "retried")
  run({ RULE })
  eq(n, 2, "and remembered once it worked")
end)

test("pipeline: dryrun logs but applies nothing and remembers nothing", function()
  local lines = setup("t.apply dryrun debug")
  local n = 0
  local run = runner("t", function() n = n + 1 end)
  local result = run({ RULE, BIND })
  eq(n, 0, "nothing applied")
  eq(result.dryrun, true)
  local found = false
  for _, l in ipairs(lines) do
    if l:find("dry run") and l:find('"would_apply"') then
      found = true
    end
  end
  assert(found, "no dry run record")

  -- Same state, now live: it must apply, because the dry run remembered nothing.
  setup("")
  local run2 = runner("t", function() n = n + 1 end)
  run2({ RULE, BIND })
  eq(n, 1)
end)

test("pipeline: dryrun on an event applies to everything beneath it, live cancels it", function()
  setup("monitorChange dryrun")
  local n = 0
  local apply = runner("t", function() n = n + 1 end)
  local event = ops.op("monitorChange", function()
    apply({ RULE })
  end)
  event()
  eq(n, 0, "inherited dryrun")

  setup("monitorChange dryrun\nt.apply live")
  apply = runner("t", function() n = n + 1 end)
  event = ops.op("monitorChange", function()
    apply({ RULE })
  end)
  event()
  eq(n, 1, "live overrides")
end)

test("pipeline: skip=<kind> drops those actions before apply", function()
  setup("t.apply skip=bind")
  local got
  local result = runner("t", function(a)
    got = a
  end)({ RULE, BIND, FOCUS })
  eq(#got, 2)
  eq(got[1].kind, "rule")
  eq(got[2].kind, "focus")
  eq(result.skipped, 1)
end)

test("pipeline: a skipped kind is not remembered as applied", function()
  setup("t.apply skip=bind")
  local seen = {}
  local run = runner("t", function(a)
    for _, x in ipairs(a) do
      seen[#seen + 1] = x.kind
    end
  end)
  run({ RULE, BIND })
  eq(table.concat(seen, ","), "rule")

  -- Edit the debug file (no invalidate, no reset): binds are no longer
  -- skipped, so they must apply now, because they were never applied before.
  ops.configure({
    read_rules = function()
      return ""
    end,
  })
  run({ RULE, BIND })
  eq(table.concat(seen, ","), "rule,bind", "rules unchanged, binds applied for the first time")
end)

-- workspaces apply ------------------------------------------------------------

local function stub_hl()
  local log = {}
  local handles = 0
  _G.hl = {
    workspace_rule = function(t)
      log[#log + 1] = string.format("rule %s %s %s", t.workspace, t.monitor, tostring(t.default))
    end,
    bind = function(keys, dsp)
      handles = handles + 1
      local id = handles
      log[#log + 1] = string.format("bind %s -> %s", keys, type(dsp) == "table" and dsp.workspace or "function")
      return {
        remove = function()
          log[#log + 1] = "unbind #" .. id
        end,
      }
    end,
    dsp = {
      focus = function(t)
        return { workspace = t.workspace }
      end,
      submap = function(name)
        return { submap = name }
      end,
      window = {
        move = function(t)
          return { workspace = t.workspace }
        end,
      },
    },
    get_active_monitor = function()
      return nil
    end,
    define_submap = function(_, fn)
      fn()
    end,
    dispatch = function(d)
      log[#log + 1] = "focus " .. tostring(d.workspace)
    end,
  }
  return log
end

test("apply: translates each kind, removing old binds once before new ones", function()
  setup()
  local log = stub_hl()
  local applier = require("systems.workspaces.apply")

  applier.apply({ RULE, BIND, { kind = "bind", key = 2, workspace = 2 }, FOCUS })
  eq(table.concat(log, "|"), "rule 1 eDP-1 true|bind SUPER + 1 -> 1|bind SUPER + 2 -> 2|focus 6")

  log = stub_hl()
  applier.apply({ { kind = "bind", key = 3, workspace = 3 } })
  -- handles from the earlier apply belong to the earlier stub; removal still runs
  eq(#log, 1, "new stub only sees the new bind")
end)

test("apply: an unknown kind is an error, not a silent skip", function()
  setup()
  stub_hl()
  local applier = require("systems.workspaces.apply")
  local ok = pcall(applier.apply, { { kind = "teleport" } })
  eq(ok, false)
end)

-- the whole system ---------------------------------------------------------------

local function mon(name, desc, focused, ws, windows)
  return {
    name = name,
    description = desc,
    focused = focused or false,
    active_workspace = ws and { name = ws, windows = windows or 0 } or nil,
    available_modes = {},
  }
end

local POLICY = { primary = "internal", repair_stale = true }

test("system: layout applies once, then nothing until the monitors change", function()
  setup()
  local log = stub_hl()
  local workspaces = require("systems.workspaces")

  local one = ctx_mod.read({ monitors = { mon("eDP-1", "panel") }, policy = POLICY })
  workspaces.layout(one)
  local first = #log
  assert(first > 10, "first layout applied rules and binds")

  workspaces.layout(one)
  eq(#log, first, "identical layout applied nothing")

  local two = ctx_mod.read({ monitors = { mon("eDP-1", "panel"), mon("DP-1", "ext") }, policy = POLICY })
  workspaces.layout(two)
  assert(#log > first, "a new layout applies")
  local joined = table.concat(log, "|")
  assert(joined:find("rule 6 DP%-1"), joined)
  assert(joined:find("unbind"), "old binds removed before rebinding")
end)

test("system: invalidate (config reload) makes the same layout apply again", function()
  setup()
  local log = stub_hl()
  local workspaces = require("systems.workspaces")
  local c = ctx_mod.read({ monitors = { mon("eDP-1", "panel") }, policy = POLICY })
  workspaces.layout(c)
  local n = #log
  workspaces.invalidate()
  workspaces.layout(c)
  eq(#log > n, true)
end)

test("system: layout under dryrun touches nothing; the plan is still logged", function()
  local lines = setup("workspaces.apply dryrun debug")
  local log = stub_hl()
  local workspaces = require("systems.workspaces")
  workspaces.layout(ctx_mod.read({ monitors = { mon("eDP-1", "panel") }, policy = POLICY }))
  eq(#log, 0, "Hyprland untouched")
  local logged = false
  for _, l in ipairs(lines) do
    if l:find('"msg":"plan"') then
      logged = true
    end
  end
  assert(logged, "plan not logged")
end)

test("system: remember and restore go back to the single-monitor workspace", function()
  setup()
  local log = stub_hl()
  local workspaces = require("systems.workspaces")

  local single = ctx_mod.read({ monitors = { mon("eDP-1", "panel", true, "4", 1) }, policy = POLICY })
  workspaces.remember(single, "4")
  workspaces.restore(single)
  eq(log[#log], "focus 4")

  local dual = ctx_mod.read({ monitors = { mon("eDP-1", "panel"), mon("DP-1", "ext") }, policy = POLICY })
  workspaces.remember(dual, "9") -- ignored: not a single-monitor state
  workspaces.restore(single)
  eq(log[#log], "focus 4", "9 was not remembered")
end)

test("system: repair moves a stale empty monitor and returns focus", function()
  setup()
  local log = stub_hl()
  local workspaces = require("systems.workspaces")
  workspaces.repair(ctx_mod.read({
    monitors = { mon("eDP-1", "panel", true, "3", 1), mon("DP-1", "ext", false, "11", 0) },
    policy = POLICY,
  }))
  eq(table.concat(log, "|"), "focus 6|focus 3")
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
