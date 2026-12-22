--- Workspaces: apply actions to Hyprland. The only place that calls it.
---
--- Deliberately dumb: it does what the actions say, in order. Deciding what
--- the actions should be is plan.lua; deciding whether to run them at all is
--- core/pipeline.lua.

local shared = require("shared")

local M = {}

-- Handles of the binds made by the last apply that contained binds. hl.bind
-- adds a bind on every call, so the previous set is removed first. Binds made
-- inside a submap are in here too.
local bind_handles = {}

--- Focus each workspace in turn, then go back to the monitor that was active.
--- Public so a switch can be run by hand and tested without pressing a key.
function M.switch(host, workspaces)
  local origin = host.get_active_monitor and host.get_active_monitor()
  local name = origin and origin.name

  for _, workspace in ipairs(workspaces) do
    host.dispatch(host.dsp.focus({ workspace = workspace }))
  end

  if name then
    host.dispatch(host.dsp.focus({ monitor = name }))
  end
end

local function remember(handle)
  bind_handles[#bind_handles + 1] = handle
end

local function apply_bind(action, host)
  local mode = action.mode or "focus"

  if mode == "focus" then
    remember(host.bind(shared.mainMod .. " + " .. action.key, host.dsp.focus({ workspace = action.workspace })))
  elseif mode == "switch" then
    local workspaces = action.workspaces
    remember(host.bind(shared.mainMod .. " + " .. action.key, function()
      M.switch(host, workspaces)
    end))
  elseif mode == "move" then
    remember(
      host.bind(
        shared.mainMod .. " + SHIFT + " .. action.key,
        host.dsp.window.move({ workspace = action.workspace, follow = false })
      )
    )
  elseif mode == "chord" then
    local name = action.submap
    remember(host.bind(shared.mainMod .. " + SHIFT + " .. action.key, host.dsp.submap(name)))
    host.define_submap(name, function()
      for _, entry in ipairs(action.entries) do
        local workspace = entry.workspace
        remember(host.bind(tostring(entry.key), function()
          host.dispatch(host.dsp.window.move({ workspace = workspace, follow = false }))
          host.dispatch(host.dsp.submap("reset"))
        end))
      end
      remember(host.bind("Escape", host.dsp.submap("reset")))
    end)
  else
    error("workspaces.apply: unknown bind mode " .. tostring(mode))
  end
end

--- Apply a list of actions, in order.
---
---@param actions workspaces.Action[]
---@param host? table  the Hyprland API, defaults to the global `hl` (tests pass a stub)
function M.apply(actions, host)
  host = host or hl

  -- Remove old binds once, before the first new one.
  local cleared = false

  for _, action in ipairs(actions) do
    if action.kind == "rule" then
      host.workspace_rule({
        workspace = action.workspace,
        monitor = action.monitor,
        default = action.default,
        persistent = action.persistent,
      })
    elseif action.kind == "bind" then
      if not cleared then
        for _, handle in ipairs(bind_handles) do
          handle:remove()
        end
        bind_handles = {}
        cleared = true
      end
      apply_bind(action, host)
    elseif action.kind == "focus" then
      host.dispatch(host.dsp.focus({ workspace = action.workspace }))
    else
      error("workspaces.apply: unknown action kind " .. tostring(action.kind))
    end
  end
end

--- Forget the binds this module made (tests).
function M.reset()
  bind_handles = {}
end

return M
