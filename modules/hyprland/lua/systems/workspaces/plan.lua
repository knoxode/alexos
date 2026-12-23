--- Workspaces: decide what the workspace setup should be. Pure functions.
---
--- Nothing here touches Hyprland. Each function takes a ctx (see ctx.lua)
--- and returns a list of action records describing what to do:
---
---   { kind = "rule",  workspace = "3", monitor = "DP-1", default = true }
---   { kind = "bind",  mode = "focus",  key = 3, workspace = 8 }
---   { kind = "bind",  mode = "switch", key = 3, workspaces = { 13, 8, 3 } }
---   { kind = "bind",  mode = "move",   key = 3, workspace = 3 }
---   { kind = "bind",  mode = "chord",  key = 2, submap = "move-2", entries = { { key = 1, workspace = 6 }, ... } }
---   { kind = "focus", workspace = "6", reason = "repair" }
---
--- A separate step applies them (and can log, filter or skip them first).
---
--- Layout: one monitor holds workspaces 1-10. With two or more, monitors are
--- put in rank order and monitor k holds the block 5(k-1)+1 to 5k: 1-5 on the
--- first, 6-10 on the second, 11-15 on the third, and so on.
---
--- Rank order: a monitor with a saved rank (lib/layouts) goes by it. Monitors
--- without one follow, the policy's primary first, then left to right by
--- position (list order when no position is known).

local layouts = require("lib.layouts")

local M = {}

local BLOCK = 5

---@class workspaces.Action
---@field kind "rule"|"bind"|"focus"
---@field workspace string|integer
---@field monitor? string
---@field default? boolean
---@field persistent? boolean
---@field mode? "focus"|"switch"|"move"|"chord"  for binds
---@field key? integer
---@field workspaces? integer[]
---@field submap? string
---@field entries? { key: integer, workspace: integer }[]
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

--- The monitors in rank order. Decided once, here, and used by every other
--- function in this file.
---
---@param monitors ctx.Monitor[]
---@param policy table
---@param db? layouts.Db  the saved arrangements; nil means none
---@return ctx.Monitor[]
function M.ranked(monitors, policy, db)
  local saved = {}
  if db and db.setups then
    local keys = {}
    for _, monitor in ipairs(monitors) do
      keys[#keys + 1] = monitor.key or monitor.description
    end
    local setup = layouts.find_setup(db, keys)
    if setup then
      for _, monitor in ipairs(monitors) do
        local entry = setup.layout[monitor.key or monitor.description]
        if entry and entry.rank then
          saved[monitor] = entry.rank
        end
      end
    end
  end

  local primary = choose_primary(monitors, policy)
  local index = {}
  local list = {}
  for i, monitor in ipairs(monitors) do
    index[monitor] = i
    list[i] = monitor
  end

  table.sort(list, function(a, b)
    local ra, rb = saved[a], saved[b]
    if ra and rb and ra ~= rb then
      return ra < rb
    end
    if (ra ~= nil) ~= (rb ~= nil) then
      return ra ~= nil
    end
    if (a == primary) ~= (b == primary) then
      return a == primary
    end
    if a.x and b.x and a.x ~= b.x then
      return a.x < b.x
    end
    return index[a] < index[b]
  end)

  return list
end

--- Which monitor is primary and which is secondary: the first two in rank
--- order (kept for callers that only care about two).
---
---@param monitors ctx.Monitor[]
---@param policy table
---@param db? layouts.Db
---@return ctx.Monitor|nil primary
---@return ctx.Monitor|nil secondary  nil with a single monitor
function M.roles(monitors, policy, db)
  local list = M.ranked(monitors, policy, db)
  return list[1], list[2]
end

--- The workspaces a monitor holds: all ten when alone, else its block of five.
---
---@param position integer  rank position, 1-based
---@param count integer  monitors connected
---@return integer first
---@return integer last
local function range(position, count)
  if count <= 1 then
    return 1, 10
  end
  return BLOCK * (position - 1) + 1, BLOCK * position
end

--- Workspace rules: which monitor each workspace lives on.
---
--- With policy.repair_stale, the first workspace of each block is marked
--- default, so a monitor that comes up empty lands on the start of its own
--- range. Rules are emitted block position by block position (1 on every
--- monitor, then 2, ...).
---
---@param ctx ctx.Context
---@return workspaces.Action[]
function M.rules(ctx)
  local actions = {}
  local repair = ctx.policy.repair_stale == true
  local list = M.ranked(ctx.monitors, ctx.policy, ctx.layouts)
  local count = #list

  if count == 0 then
    return actions
  end

  if count == 1 then
    for i = 1, 10 do
      actions[#actions + 1] = {
        kind = "rule",
        workspace = tostring(i),
        monitor = list[1].name,
        default = repair and i == 1,
        persistent = true,
      }
    end
    return actions
  end

  for i = 1, BLOCK do
    for position, monitor in ipairs(list) do
      actions[#actions + 1] = {
        kind = "rule",
        workspace = tostring(BLOCK * (position - 1) + i),
        monitor = monitor.name,
        default = repair and i == 1,
        persistent = true,
      }
    end
  end

  return actions
end

--- Keys. Every key action is a `bind`; `mode` says what it does.
---
--- Focus (SUPER + key):
---   One monitor (or none, mid-hotplug): key N focuses workspace N, all ten
---   (`focus`; key 0 stands for workspace 10). Two or more: only keys 1-5,
---   one `switch` each: it focuses that key's workspace on every monitor,
---   then puts focus back on the monitor you were on.
---
--- Moving a window (SUPER + SHIFT + key):
---   Up to two monitors: key N sends the window to workspace N (`move`, all
---   ten). Three or more: SUPER + SHIFT + <monitor rank, 1-9> opens a submap
---   (`chord`) in which keys 1-5 send the window to that monitor's workspace
---   1-5; Escape leaves it.
---
---@param ctx ctx.Context
---@return workspaces.Action[]
function M.binds(ctx)
  local actions = {}
  local count = #ctx.monitors

  if count < 2 then
    for i = 1, 10 do
      actions[#actions + 1] = { kind = "bind", mode = "focus", key = i % 10, workspace = i }
    end
  else
    for i = 1, BLOCK do
      local workspaces = {}
      for position = count, 1, -1 do
        workspaces[#workspaces + 1] = BLOCK * (position - 1) + i
      end
      actions[#actions + 1] = { kind = "bind", mode = "switch", key = i, workspaces = workspaces }
    end
  end

  if count <= 2 then
    for i = 1, 10 do
      actions[#actions + 1] = { kind = "bind", mode = "move", key = i % 10, workspace = i }
    end
  else
    for position = 1, math.min(count, 9) do
      local entries = {}
      for i = 1, BLOCK do
        entries[#entries + 1] = { key = i, workspace = BLOCK * (position - 1) + i }
      end
      actions[#actions + 1] = {
        kind = "bind",
        mode = "chord",
        key = position,
        submap = "move-" .. position,
        entries = entries,
      }
    end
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

  local list = M.ranked(ctx.monitors, ctx.policy, ctx.layouts)
  if #list == 0 then
    return actions
  end

  -- monitor -> the workspace it should be moved to, for stale monitors only
  local repaired = {}
  for position, monitor in ipairs(list) do
    local lo, hi = range(position, #list)
    local workspace = monitor.active_workspace
    local number = workspace and tonumber(workspace.name)
    local valid = number and number >= lo and number <= hi
    local empty = not workspace or workspace.windows == 0

    if not valid and empty then
      repaired[monitor] = tostring(lo)
      actions[#actions + 1] = { kind = "focus", workspace = tostring(lo), reason = "repair" }
    end
  end

  -- Repairing another monitor moves focus to it. Go back to the monitor the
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
