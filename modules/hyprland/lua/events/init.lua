--- Events: Hyprland events and timers, as operations.
---
--- Each handler is an operation (core/ops), so the debug file can select it
--- (`events.*`) and everything it calls nests beneath it in the log. An
--- event reads one snapshot (ctx) and passes it to the systems, which plan
--- and apply.

local ops = require("core.ops")
local pipeline = require("core.pipeline")
local ctx_mod = require("ctx")
local policy = require("policy")
local ipc = require("core.ipc")
local power_source = require("lib.power")
local automation = require("lib.automation")

local appearance = require("systems.appearance")
local autostart = require("systems.autostart")
local brightness = require("systems.brightness")
local display = require("systems.display")
local power = require("systems.power")
local workspaces = require("systems.workspaces")

local M = {}

--- Monitors a monitor.removed event reported gone and that have not been
--- seen again since. Hyprland may keep listing them for a moment, so every
--- snapshot leaves them out until a monitor.added for the same name clears it.
local pending_removal = {}

--- A snapshot of the world. `on_AC` is read from the system when not given.
---
---@param on_AC? boolean
---@return ctx.Context
local function snapshot(on_AC)
  if on_AC == nil then
    on_AC = power_source.is_on_AC()
  end

  return ctx_mod.read({ policy = policy, on_AC = on_AC, exclude = pending_removal })
end

--- A snapshot for code that does not look at power (workspaces).
local function snapshot_monitors()
  return ctx_mod.read({ policy = policy, exclude = pending_removal })
end

-- Hyprland can report a monitor change before hl.get_monitors() agrees, in
-- either direction (a new monitor not listed yet, a removed one still
-- listed). Workspace rules also take effect only after the running callback
-- returns. So a short time later the layout is planned again from a fresh
-- snapshot, then stale workspaces are repaired. Replanning an unchanged
-- layout applies nothing, so repeating this is free.
local settle = ops.op("events.settle", function()
  local ctx = snapshot_monitors()
  workspaces.layout(ctx)
  workspaces.repair(ctx)
  workspaces.restore(ctx)
end)

-- Catch monitors that appear after the first startup pass.
local startup_catchup = ops.op("events.startupCatchup", function()
  local ctx = snapshot_monitors()
  workspaces.layout(ctx)
  workspaces.repair(ctx)
end)

local brightness_refresh = ops.op("events.brightnessRefresh", function()
  brightness.update(snapshot())
end)

local monitor_change = ops.op("events.monitorChange", function()
  local ctx = snapshot()

  appearance.update(ctx)
  workspaces.layout(ctx)
  ops.after(200, settle)
  ops.after(1500, settle)

  if policy.dynamic_monitors then
    display.configure(ctx)
  end

  if policy.automatic_brightness then
    brightness.update(ctx)
  end
end)

-- What reacts to the power source (AC or battery), apart from power profiles.
local power_source_changed = ops.op("events.powerSourceChanged", function(on_AC)
  local ctx = snapshot(on_AC)

  appearance.update(ctx)
  workspaces.layout(ctx)

  if policy.dynamic_monitors then
    display.configure(ctx)
  end

  brightness.update(ctx)
end)

-- Power profiles have their own operation, so they can be included for
-- machines with a battery and left out for those without, and so a monitor
-- change and a power change never touch each other.
local power_profile = ops.op("events.powerProfile", function(on_AC)
  power.configure(snapshot(on_AC))
end)

-- The Noctalia battery/AC hooks: both reactions, composed.
local power_change = ops.op("events.powerChange", function(on_AC)
  power_source_changed(on_AC)
  power_profile(on_AC)
end)

-- Apply a system again after its pause ended. What the pipeline remembers as
-- sent is forgotten first: while paused the value may have been changed by
-- hand, and "same as last time" must not hide that.
local function refresh(target)
  pipeline.invalidate(target)

  if target == "brightness" then
    brightness.update(snapshot())
  elseif target == "power" then
    local ctx = snapshot()
    if ctx.has_battery then
      power.configure(ctx)
    end
  end
end

local automation_ended = ops.op("events.automationEnded", function()
  for _, target in ipairs(automation.expire()) do
    ops.info("pause ended", { target = target })
    refresh(target)
  end
end)

--- Make sure something runs when the next timed pause ends. A timer that fires
--- early or late is harmless: it only ends the pauses whose time has come.
local function watch_automation()
  local seconds = automation.next_expiry()
  if seconds then
    ops.after(seconds * 1000, automation_ended)
  end
end

local startup = ops.op("events.startup", function()
  local ctx = snapshot()

  appearance.update(ctx)
  workspaces.layout(ctx)
  workspaces.repair(ctx)

  if policy.repair_stale then
    ops.after(2000, startup_catchup)
  end

  -- Hosts with declarative monitor rules (dynamic_monitors = false) never
  -- have their modes overridden at runtime, whichever event runs.
  if policy.dynamic_monitors then
    display.configure(ctx)
  end

  brightness.update(ctx)

  -- A machine with no battery has no power profile to follow.
  if ctx.has_battery then
    power_profile(ctx.on_AC)
  end

  ops.every(30 * 60 * 1000, brightness_refresh)
  watch_automation()

  -- Applications start last, after the workspace layout is in place.
  autostart.session()
  autostart.apps(ctx)
end)

--- The name of a monitor event argument, or nil if it has none.
local function monitor_name(monitor)
  local ok, name = pcall(function()
    return monitor.name
  end)
  return ok and type(name) == "string" and name or nil
end

local function listed_names()
  local names = {}
  for _, monitor in ipairs(hl.get_monitors()) do
    names[#names + 1] = monitor.name
  end
  return names
end

local on_added = ops.op("events.monitorAdded", function(monitor)
  local name = monitor_name(monitor)
  ops.debug("monitor.added", { name = name, listed = listed_names() })
  if name then
    pending_removal[name] = nil -- seen again: stop leaving it out
  end
  monitor_change()
end)

local on_removed = ops.op("events.monitorRemoved", function(monitor)
  -- Records what the event really carries and whether the monitor is still
  -- listed when it fires: the facts the removal handling depends on.
  local name = monitor_name(monitor)
  ops.debug("monitor.removed", { arg = type(monitor), name = name, listed = listed_names() })
  if name then
    pending_removal[name] = true
  end
  monitor_change()
end)

local on_workspace = ops.op("events.workspaceActive", function(workspace)
  workspaces.remember(snapshot_monitors(), workspace and workspace.name)
end)

local on_reload = ops.op("events.configReloaded", function()
  -- A reload resets Hyprland's rules, binds and decoration settings, so
  -- nothing the pipeline remembers as applied is still true.
  pipeline.invalidate()
  watch_automation()
  monitor_change()
end)

local on_shutdown = ops.op("events.shutdown", function()
  autostart.shutdown()
end)

function M.register()
  -- What was paused before a reload or a reboot is still paused. Reading the
  -- file only: the timer for a timed pause is set when Hyprland is running.
  automation.load()

  ops.on("hyprland.start", startup)
  ops.on("hyprland.shutdown", on_shutdown)
  ops.on("monitor.added", on_added)
  ops.on("monitor.removed", on_removed)
  ops.on("workspace.active", on_workspace)
  ops.on("config.reloaded", on_reload)

  -- Entry points for other programs: `aos hypr ipc call <name> [args]`.
  ipc.register("ping", {
    description = "Log a pong: checks the way in",
    run = function()
      ops.info("pong")
    end,
  })
  ipc.register("power.source", {
    description = "The power source changed",
    args = { { name = "source", choices = { "ac", "battery" } } },
    run = function(source)
      power_change(source == "ac")
    end,
  })
  ipc.register("automation.pause", {
    description = "Stop brightness or power profiles following the automation: until resumed, or for a time (30m, 2h, 1d)",
    args = {
      { name = "what", choices = { "brightness", "power", "all" } },
      { name = "duration", optional = true },
    },
    validate = function(_, duration)
      if duration then
        local _, err = automation.parse_duration(duration)
        return err
      end
    end,
    run = function(what, duration)
      local seconds = duration and automation.parse_duration(duration) or nil
      local targets = automation.resolve(what)
      automation.pause(targets, seconds)
      ops.info("paused", { targets = targets, seconds = seconds })
      watch_automation()
    end,
  })
  ipc.register("automation.resume", {
    description = "Let brightness or power profiles follow the automation again, and apply them now",
    args = { { name = "what", choices = { "brightness", "power", "all" } } },
    run = function(what)
      local resumed = automation.resume(automation.resolve(what))
      ops.info("resumed", { targets = resumed })
      for _, target in ipairs(resumed) do
        refresh(target)
      end
    end,
  })
  ipc.register("monitors.refresh", {
    description = "Plan monitors, workspaces and brightness again now",
    run = function()
      monitor_change()
    end,
  })
end

-- Older Noctalia hook configs call these. Kept until its hooks use
-- `aos hypr ipc call power.source`; delete them then.
function OnBatteryHook()
  ipc.call("power.source", "battery")
end

function OnACHook()
  ipc.call("power.source", "ac")
end

return M
