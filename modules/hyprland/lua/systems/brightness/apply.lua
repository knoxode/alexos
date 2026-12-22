--- Brightness: run the host's brightness command.

local plan = require("systems.brightness.plan")

local M = {}

---@param actions { kind: string, percent: integer, command?: string }[]
---@param host? table  the Hyprland API, defaults to the global `hl`
function M.apply(actions, host)
  host = host or hl

  for _, action in ipairs(actions) do
    if action.kind == "brightness" then
      local command = action.command or plan.DEFAULT_COMMAND
      host.exec_cmd((command:gsub("%{percent%}", tostring(math.floor(action.percent)))))
    else
      error("brightness.apply: unknown action kind " .. tostring(action.kind))
    end
  end
end

return M
