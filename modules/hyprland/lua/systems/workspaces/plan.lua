--- Workspaces: decide what the workspace setup should be. Pure functions.
---
--- Nothing here touches Hyprland. Each function takes a ctx (see ctx.lua)
--- and returns a list of action records describing what to do:
---
---   { kind = "rule",  workspace = "3", monitor = "DP-1", default = true }
---   { kind = "bind",  key = 3, workspace = 8 }
---   { kind = "focus", workspace = "6", reason = "repair" }
---
--- A separate step applies them (and can log, filter or skip them first).
---
--- Layout: one monitor holds workspaces 1-10. With two or more, workspaces
--- 1-5 go on the primary and 6-10 on the first other monitor.

local M = {}

---@class workspaces.Action
---@field kind "rule"|"bind"|"focus"
---@field workspace string|integer
---@field monitor? string
---@field default? boolean
---@field key? integer
---@field reason? string

--- Choose the primary monitor. Preference order:
---   1. a monitor whose description starts with policy.primary_desc
---   2. eDP-1 if policy.primary == "internal", otherwise the first
---      monitor that is not eDP-1
---   3. the first monitor
---
---@param monitors ctx.Monitor[]
---@param policy table
---@return ctx.Monitor|nil
local function choose_primary(monitors, policy)
  if policy.primary_desc then
    for _, monitor in ipairs(monitors) do
      if monitor.description:sub(1, #policy.primary_desc) == policy.primary_desc then
        return monitor
      end
    end
  end

  local internal = policy.primary == "internal"
  for _, monitor in ipairs(monitors) do
    if (monitor.name == "eDP-1") == internal then
      return monitor
    end
  end

  return monitors[1]
end

--- Which monitor is primary and which is secondary. Decided once, here, and
--- used by every other function in this file.
---
---@param monitors ctx.Monitor[]
---@param policy table
---@return ctx.Monitor|nil primary
---@return ctx.Monitor|nil secondary  nil with a single monitor
function M.roles(monitors, policy)
  local primary = choose_primary(monitors, policy)
  if not primary then
    return nil, nil
  end

  for _, monitor in ipairs(monitors) do
    if monitor ~= primary then
      return primary, monitor
    end
  end

  return primary, nil
end

--- Workspace rules: which monitor each workspace lives on.
---
--- With policy.repair_stale, workspace 1 (and 6) are marked default, so a
--- monitor that comes up empty lands on the start of its own range.
---
---@param ctx ctx.Context
---@return workspaces.Action[]
function M.rules(ctx)
  local actions = {}
  local repair = ctx.policy.repair_stale == true
  local primary, secondary = M.roles(ctx.monitors, ctx.policy)

  if not primary then
    return actions
  end

  if not secondary then
    for i = 1, 10 do
      actions[#actions + 1] = {
        kind = "rule",
        workspace = tostring(i),
        monitor = primary.name,
        default = repair and i == 1,
      }
    end
    return actions
  end

  for i = 1, 5 do
    actions[#actions + 1] = {
      kind = "rule",
      workspace = tostring(i),
      monitor = primary.name,
      default = repair and i == 1,
    }
    actions[#actions + 1] = {
      kind = "rule",
      workspace = tostring(i + 5),
      monitor = secondary.name,
      default = repair and i == 1,
    }
  end

  return actions
end

--- Focus keys (SUPER + key).
---
--- One monitor: key N focuses workspace N, for all ten. Two or more: only
--- keys 1-5 are bound, and each is bound twice, in this order: focus
--- workspace N+5 (on the other monitor), then workspace N, so both monitors
--- change together. Keys 6-0 are unbound. Key 0 stands for workspace 10.
---
---@param ctx ctx.Context
---@return workspaces.Action[]
function M.binds(ctx)
  local actions = {}
  local paired = #ctx.monitors >= 2

  for i = 1, paired and 5 or 10 do
    local key = i % 10

    if paired then
      actions[#actions + 1] = { kind = "bind", key = key, workspace = i + 5 }
    end
    actions[#actions + 1] = { kind = "bind", key = key, workspace = i }
  end

  return actions
end

--- The whole layout: rules, then binds.
---
---@param ctx ctx.Context
---@return workspaces.Action[]
function M.layout(ctx)
  local actions = M.rules(ctx)
  for _, action in ipairs(M.binds(ctx)) do
    actions[#actions + 1] = action
  end
  return actions
end

--- Repair a monitor that came up empty on a workspace outside its range
--- (for example workspace 11, before the default rules took effect). A
--- monitor already on a valid workspace, or one with windows, is left alone.
---
--- Plan this from a fresh ctx taken after the rules have applied.
---
---@param ctx ctx.Context
---@return workspaces.Action[]
function M.repair(ctx)
  local actions = {}
  if ctx.policy.repair_stale ~= true then
    return actions
  end

  local primary, secondary = M.roles(ctx.monitors, ctx.policy)
  if not primary then
    return actions
  end

  -- monitor -> the workspace it should be moved to, for stale monitors only
  local repaired = {}
  local function check(monitor, default, lo, hi)
    local workspace = monitor.active_workspace
    local number = workspace and tonumber(workspace.name)
    local valid = number and number >= lo and number <= hi
    local empty = not workspace or workspace.windows == 0

    if not valid and empty then
      repaired[monitor] = default
      actions[#actions + 1] = { kind = "focus", workspace = default, reason = "repair" }
    end
  end

  if secondary then
    check(primary, "1", 1, 5)
    check(secondary, "6", 6, 10)
  else
    check(primary, "1", 1, 10)
  end

  -- Repairing the secondary moves focus to it. Go back to the monitor the
  -- user was on: its own workspace, or the repaired one if it was stale.
  if #actions > 0 then
    for _, monitor in ipairs(ctx.monitors) do
      if monitor.focused then
        local target = repaired[monitor] or (monitor.active_workspace and monitor.active_workspace.name)
        if target then
          actions[#actions + 1] = { kind = "focus", workspace = target, reason = "refocus" }
        end
        break
      end
    end
  end

  return actions
end

--- Go back to the workspace remembered while a single monitor was connected,
--- once only one monitor is left.
---
---@param ctx ctx.Context
---@param remembered string|nil
---@return workspaces.Action[]
function M.restore(ctx, remembered)
  if #ctx.monitors == 1 and remembered then
    return { { kind = "focus", workspace = remembered, reason = "restore" } }
  end
  return {}
end

return M
