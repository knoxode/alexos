--- Brightness: apply actions to Hyprland (through Noctalia).

local M = {}

---@param actions { kind: string, percent: integer }[]
---@param host? table  the Hyprland API, defaults to the global `hl`
function M.apply(actions, host)
  host = host or hl

  for _, action in ipairs(actions) do
    if action.kind == "brightness" then
      host.exec_cmd(string.format("noctalia msg brightness-set '*' %d", action.percent))
    else
      error("brightness.apply: unknown action kind " .. tostring(action.kind))
    end
  end
end

return M
