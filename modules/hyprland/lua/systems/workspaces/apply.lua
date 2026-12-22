--- Workspaces: apply actions to Hyprland. The only place that calls it.
---
--- Deliberately dumb: it does what the actions say, in order. Deciding what
--- the actions should be is plan.lua; deciding whether to run them at all is
--- core/pipeline.lua.

local shared = require("shared")

local M = {}

-- Handles of the binds made by the last apply that contained binds. hl.bind
-- adds a bind on every call, so the previous set is removed first.
local bind_handles = {}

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
      bind_handles[#bind_handles + 1] =
        host.bind(shared.mainMod .. " + " .. action.key, host.dsp.focus({ workspace = action.workspace }))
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
