-- Tests for the autostart system. Run from the repo root:
--   lua modules/hyprland/tests/autostart_test.lua
--
-- Differential: the old exec.lua (from the hypr-lua worktree, skipped if
-- absent) is run against a recording stub, and the new system must produce
-- the same commands in the same order.

package.path = "modules/hyprland/lua/?.lua;modules/hyprland/lua/?/init.lua;" .. package.path

local OLD_ROOT = os.getenv("HOME") .. "/alexos/.worktrees/hypr-lua/modules/home/hyprland"
local OLD_AVAILABLE = io.open(OLD_ROOT .. "/exec.lua", "r") ~= nil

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

-- What nomad's generated host.lua lists today.
local LIST = {
  { name = "noctalia", command = "noctalia" },
  { name = "discord", command = "DiscordCanary", workspace = "special:apps silent" },
  { name = "obsidian", command = "obsidian", workspace = "special:apps silent" },
  { name = "spotify", command = "spotify", workspace = "special:apps silent" },
}

local function ctx_with(autostart)
  return ctx_mod.read({ policy = { autostart = autostart }, monitors = {} })
end

test("plan: apps come out in the policy's order, with their workspace", function()
  local plan = require("systems.autostart.plan")
  local actions = plan.apps(ctx_with(LIST))
  eq(#actions, 4)
  eq(actions[1].command, "noctalia")
  eq(actions[1].workspace, nil)
  eq(actions[2].command, "DiscordCanary")
  eq(actions[2].workspace, "special:apps silent")
  eq(actions[4].command, "spotify")
  eq(actions[1].kind, "launch")
end)

test("plan: no autostart list means nothing to launch", function()
  local plan = require("systems.autostart.plan")
  eq(#plan.apps(ctx_with(nil)), 0)
  eq(#plan.apps(ctx_with({})), 0)
end)

test("plan: the session command sets the environment, then restarts the session target", function()
  local plan = require("systems.autostart.plan")
  local session = plan.session()
  eq(#session, 1)
  eq(session[1].kind, "shell")
  local command = session[1].command
  assert(command:find("dbus%-update%-activation%-environment %-%-systemd"), command)
  assert(command:find("systemctl %-%-user stop hyprland%-session.target"), command)
  assert(command:find("systemctl %-%-user start hyprland%-session.target"), command)
  assert(command:find("stop") < command:find("start hyprland"), "stop before start")
end)

test("apply: launches with the workspace option only when there is one", function()
  local applier = require("systems.autostart.apply")
  local calls = {}
  local host = {
    exec_cmd = function(command, opts)
      calls[#calls + 1] = { command = command, workspace = opts and opts.workspace, has_opts = opts ~= nil }
    end,
  }
  applier.apply({
    { kind = "shell", command = "echo hi" },
    { kind = "launch", command = "a" },
    { kind = "launch", command = "b", workspace = "special:apps silent" },
  }, host)
  eq(#calls, 3)
  eq(calls[2].has_opts, false, "no options table without a workspace")
  eq(calls[3].workspace, "special:apps silent")
  eq(pcall(applier.apply, { { kind = "teleport" } }, host), false, "unknown kinds are errors")
end)

test("shutdown: stops the session target, synchronously", function()
  local applier = require("systems.autostart.apply")
  local ran = {}
  applier.shutdown(function(command)
    ran[#ran + 1] = command
  end)
  eq(#ran, 1)
  eq(ran[1], "systemctl --user stop hyprland-session.target && sleep 0.1")
end)

test("system: apps launch through the pipeline, and dryrun launches nothing", function()
  local launched = {}
  _G.hl = {
    exec_cmd = function(command)
      launched[#launched + 1] = command
    end,
  }
  package.loaded["systems.autostart"] = nil
  local autostart = require("systems.autostart")
  autostart.apps(ctx_with(LIST))
  eq(#launched, 4)

  launched = {}
  ops.configure({ read_rules = function() return "autostart.apply dryrun" end })
  autostart.apps(ctx_with(LIST))
  eq(#launched, 0, "dry run")
end)

test("differential: same commands, same order, as the old exec.lua start handlers", function()
  if not OLD_AVAILABLE then
    print("      (skipped: old implementation not found)")
    return
  end

  -- Run the old file against a recording stub.
  local handlers = {}
  local old_calls = {}
  local real_execute = os.execute
  _G.hl = {
    on = function(event, fn)
      handlers[#handlers + 1] = { event = event, fn = fn }
    end,
    exec_cmd = function(command, opts)
      old_calls[#old_calls + 1] = { command = command, workspace = opts and opts.workspace }
    end,
  }
  package.path = package.path .. ";" .. OLD_ROOT .. "/?.lua"
  package.loaded["exec"] = nil
  dofile(OLD_ROOT .. "/exec.lua")
  for _, handler in ipairs(handlers) do
    if handler.event == "hyprland.start" then
      handler.fn()
    end
  end

  -- And the old shutdown handler, with os.execute recorded, not run.
  local old_shutdown
  os.execute = function(command)
    old_shutdown = command
  end
  for _, handler in ipairs(handlers) do
    if handler.event == "hyprland.shutdown" then
      handler.fn()
    end
  end
  os.execute = real_execute

  -- The new system.
  local new_calls = {}
  _G.hl = {
    exec_cmd = function(command, opts)
      new_calls[#new_calls + 1] = { command = command, workspace = opts and opts.workspace }
    end,
  }
  package.loaded["systems.autostart"] = nil
  local autostart = require("systems.autostart")
  autostart.session()
  autostart.apps(ctx_with(LIST))
  local new_shutdown
  require("systems.autostart.apply").shutdown(function(command)
    new_shutdown = command
  end)

  eq(#new_calls, #old_calls, "number of commands")
  for i, old in ipairs(old_calls) do
    eq(new_calls[i].command, old.command, "command " .. i)
    eq(new_calls[i].workspace, old.workspace, "workspace " .. i)
  end
  eq(new_shutdown, old_shutdown, "shutdown command")
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
