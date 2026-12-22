-- Hotplug simulation: wonky-monitor timing against the real events code.
--
-- A fake Hyprland with a virtual clock. Monitors can linger in
-- hl.get_monitors() after their removal event, show up late after their add
-- event, flap, or fire duplicate events. The real events, workspaces system,
-- pipeline and ops run against it. The old implementation (from the hypr-lua
-- worktree, if present) runs the same scenarios for comparison.
--
--   XDG_STATE_HOME=$(mktemp -d) lua modules/hyprland/tests/hotplug_sim_test.lua
--
-- (XDG_STATE_HOME keeps the old code's log file out of ~/.local/state.)

local NEW_ROOT = "modules/hyprland/lua"
local OLD_ROOT = os.getenv("HOME") .. "/alexos/.worktrees/hypr-lua/modules/home/hyprland"

-- Modules that are not under test: stubbed identically for old and new.
local POLICY = { dynamic_monitors = true, automatic_brightness = true, primary = "internal", repair_stale = true }

local BASE = {}
for name in pairs(package.loaded) do
  BASE[name] = true
end
local BASE_PATH = package.path

local function load_code(root)
  for name in pairs(package.loaded) do
    if not BASE[name] then
      package.loaded[name] = nil
    end
  end
  package.path = root .. "/?.lua;" .. root .. "/?/init.lua;" .. BASE_PATH
  package.preload["host"] = function()
    -- Like the generated host.lua: hostname, coordinates and the host policy.
    return { hostname = "nomad", latitude = 51.75, longitude = -1.25, policy = POLICY }
  end
  package.preload["machine_specific"] = function()
    return { policy = POLICY }
  end
  package.preload["systems.display"] = function()
    return { configure_display_environment = function() end, update_brightness = function() end }
  end
  package.preload["systems.powerManagement"] = function()
    return { configure = function() end }
  end
  package.preload["helpers.power"] = function()
    return { is_on_AC = function() return true end }
  end
  -- New code: no network, no sysfs.
  package.preload["lib.sun"] = function()
    return {
      times = function() return nil end,
      effective = function() return nil, nil end,
    }
  end
  package.preload["lib.power"] = function()
    return { is_on_AC = function() return true end }
  end
end

-- The fake world ---------------------------------------------------------------

local function new_world()
  local w = { now = 0, timers = {}, handlers = {}, monitors = {}, rules = {}, binds = {} }

  local function visible(m)
    return w.now >= m.shown_from and w.now < m.gone_at
  end

  function w.add_monitor(name, shown_from, active)
    local m = {
      shown_from = shown_from,
      gone_at = math.huge,
      removed_at = math.huge,
      obj = {
        name = name,
        description = name == "eDP-1" and "Laptop panel" or "External display",
        focused = name == "eDP-1",
        available_modes = {},
        active_workspace = { name = active, windows = 1 },
      },
    }
    w.monitors[#w.monitors + 1] = m
    return m
  end

  w.hl = {
    on = function(event, fn)
      w.handlers[event] = w.handlers[event] or {}
      table.insert(w.handlers[event], fn)
    end,
    timer = function(fn, opts)
      w.timers[#w.timers + 1] = { at = w.now + opts.timeout, fn = fn, every = opts.type == "repeat" and opts.timeout or nil }
    end,
    get_monitors = function()
      local out = {}
      for _, m in ipairs(w.monitors) do
        if visible(m) then
          out[#out + 1] = m.obj
        end
      end
      return out
    end,
    workspace_rule = function(t)
      w.rules[t.workspace] = t.monitor
    end,
    bind = function(keys, dsp)
      -- Only the SUPER + key focus binds are compared. Moving a window (SHIFT)
      -- and the keys inside a submap (no modifier) are other behaviour.
      local relevant = keys:find("SHIFT") == nil and keys:find("SUPER") ~= nil
      local b = { key = tonumber(keys:match("(%d)$")), alive = true, relevant = relevant }
      if type(dsp) == "function" then
        b.fn = dsp -- a switch: what it focuses is found by running it
      else
        b.ws = dsp.workspace
      end
      w.binds[#w.binds + 1] = b
      return {
        remove = function()
          b.alive = false
        end,
      }
    end,
    define_submap = function(_, fn)
      fn()
    end,
    get_active_monitor = function()
      return nil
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
    dispatch = function(d)
      if w.capture and d.workspace then
        w.capture[#w.capture + 1] = d.workspace
      end
    end,
    notification = { create = function() end },
    config = function() end,
    monitor = function() end,
    exec_cmd = function() end,
  }

  function w.emit(event, arg)
    for _, fn in ipairs(w.handlers[event] or {}) do
      fn(arg)
    end
  end

  function w.advance(ms)
    local target = w.now + ms
    while true do
      local nxt, idx
      for i, t in ipairs(w.timers) do
        if t.at <= target and (not nxt or t.at < nxt.at) then
          nxt, idx = t, i
        end
      end
      if not nxt then
        break
      end
      w.now = nxt.at
      if nxt.every then
        nxt.at = nxt.at + nxt.every
      else
        table.remove(w.timers, idx)
      end
      nxt.fn()
    end
    w.now = target
  end

  --- A monitor is plugged in: the event fires now, hl.get_monitors() lists
  --- it `lag` ms later.
  function w.plug(name, lag)
    local m = w.add_monitor(name, w.now + lag, "6")
    w.emit("monitor.added", m.obj)
    return m
  end

  --- A monitor is unplugged: the event fires now, hl.get_monitors() keeps
  --- listing it for `linger` ms.
  function w.unplug(name, linger)
    for _, m in ipairs(w.monitors) do
      if m.obj.name == name and m.removed_at == math.huge then
        m.removed_at = w.now
        m.gone_at = w.now + linger
        w.emit("monitor.removed", m.obj)
        return m
      end
    end
  end

  --- The monitors that really exist right now.
  function w.truth()
    local names = {}
    for _, m in ipairs(w.monitors) do
      if m.removed_at > w.now then
        names[#names + 1] = m.obj.name
      end
    end
    table.sort(names)
    return names
  end

  return w
end

-- What the final state must be, from the monitors that really exist ------------

local function expected(truth)
  local rules, binds = {}, {}
  if #truth == 1 then
    for i = 1, 10 do
      rules[tostring(i)] = "eDP-1"
      binds[i % 10] = tostring(i)
    end
  else
    for i = 1, 5 do
      rules[tostring(i)] = "eDP-1"
      rules[tostring(i + 5)] = "DP-1"
      binds[i] = i .. "," .. (i + 5)
    end
  end
  return rules, binds
end

local function actual(w)
  local per_key = {}
  for _, b in ipairs(w.binds) do
    if b.alive and b.relevant then
      per_key[b.key] = per_key[b.key] or {}
      if b.fn then
        w.capture = {}
        b.fn()
        for _, ws in ipairs(w.capture) do
          table.insert(per_key[b.key], tonumber(ws))
        end
        w.capture = nil
      else
        table.insert(per_key[b.key], tonumber(b.ws))
      end
    end
  end
  local binds = {}
  for key, list in pairs(per_key) do
    table.sort(list)
    binds[key] = table.concat(list, ",")
  end
  return w.rules, binds
end

--- Compare; returns nil when right, otherwise a one-line reason.
local function verdict(w)
  local truth = w.truth()
  local want_rules, want_binds = expected(truth)
  local got_rules, got_binds = actual(w)

  for ws = 1, 10 do
    local key = tostring(ws)
    if got_rules[key] ~= want_rules[key] then
      return string.format("ws%s on %s, want %s (monitors: %s)", key, tostring(got_rules[key]), tostring(want_rules[key]), table.concat(truth, "+"))
    end
  end
  for key = 0, 9 do
    if got_binds[key] ~= want_binds[key] then
      return string.format("key %d -> {%s}, want {%s} (monitors: %s)", key, tostring(got_binds[key]), tostring(want_binds[key]), table.concat(truth, "+"))
    end
  end
  return nil
end

-- Scenarios ------------------------------------------------------------------------

--- Each scenario starts from a booted single-monitor system and ends with
--- everything settled.
local SCENARIOS = {
  { "plug, listed at once", function(w) w.plug("DP-1", 0) end },
  { "plug, listed 100ms late", function(w) w.plug("DP-1", 100) end },
  { "plug, listed 600ms late", function(w) w.plug("DP-1", 600) end },
  { "unplug, gone at once", function(w) w.plug("DP-1", 0); w.advance(3000); w.unplug("DP-1", 0) end },
  { "unplug, lingers 100ms", function(w) w.plug("DP-1", 0); w.advance(3000); w.unplug("DP-1", 100) end },
  { "unplug, lingers 600ms", function(w) w.plug("DP-1", 0); w.advance(3000); w.unplug("DP-1", 600) end },
  { "unplug, lingers 5s", function(w) w.plug("DP-1", 0); w.advance(3000); w.unplug("DP-1", 5000) end },
  {
    "removed event fires twice",
    function(w)
      w.plug("DP-1", 0)
      w.advance(3000)
      local m = w.unplug("DP-1", 0)
      w.emit("monitor.removed", m.obj)
    end,
  },
  {
    "flap: unplug then replug within 50ms",
    function(w)
      w.plug("DP-1", 0)
      w.advance(3000)
      w.unplug("DP-1", 0)
      w.advance(50)
      w.plug("DP-1", 0)
    end,
  },
  {
    "flap: plug, then unplug within 50ms",
    function(w)
      w.plug("DP-1", 0)
      w.advance(50)
      w.unplug("DP-1", 100)
    end,
  },
}

local function run_scenario(root, scenario)
  load_code(root)
  local w = new_world()
  w.add_monitor("eDP-1", 0, "1")
  _G.hl = w.hl
  _G.apply_battery_optimisations = function() end

  local ok, err = pcall(function()
    local Events = require("events")
    -- The old code registers its operations with Notify; the new code has
    -- no Notify and no Events.operations.
    local has_notify, Notify = pcall(require, "helpers.notify")
    local ops = package.loaded["core.ops"]
    if ops then
      ops.configure({
        sink = function() end,
        notify = function() end,
        read_rules = function()
          return ""
        end,
      })
    end
    if has_notify and Events.operations then
      Notify.register(Events.operations)
    end
    Events.register()
    w.emit("hyprland.start")
    w.advance(3000)
    scenario[2](w)
    w.advance(11000)
  end)

  if not ok then
    return "error: " .. (tostring(err):gsub("\n.*", ""))
  end
  return verdict(w)
end

local function exists(path)
  local f = io.open(path, "r")
  if f then
    f:close()
  end
  return f ~= nil
end

-- Run --------------------------------------------------------------------------------

local have_old = exists(OLD_ROOT .. "/events/init.lua")
local failures = 0

print(string.format("%-40s %-5s %s", "scenario", "NEW", have_old and "OLD (hypr-lua worktree)" or ""))
for _, scenario in ipairs(SCENARIOS) do
  local new_result = run_scenario(NEW_ROOT, scenario)
  local old_result = have_old and run_scenario(OLD_ROOT, scenario) or nil
  if new_result then
    failures = failures + 1
  end
  print(string.format("%-40s %-5s %s", scenario[1], new_result and "FAIL" or "ok", have_old and (old_result and ("FAIL: " .. old_result) or "ok") or ""))
  if new_result then
    print("      new: " .. new_result)
  end
end

print(string.format("\nnew implementation: %d of %d scenarios failed", failures, #SCENARIOS))
os.exit(failures == 0 and 0 or 1)
