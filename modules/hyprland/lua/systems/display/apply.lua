--- Display: apply actions to Hyprland.

local M = {}

---@param actions { kind: string, output: string, mode: string, position: string, scale: integer }[]
---@param host? table  the Hyprland API, defaults to the global `hl`
function M.apply(actions, host)
  host = host or hl

  for _, action in ipairs(actions) do
    if action.kind == "monitor" then
      host.monitor({
        output = action.output,
        mode = action.mode,
        position = action.position,
        scale = action.scale,
      })
    else
      error("display.apply: unknown action kind " .. tostring(action.kind))
    end
  end
end

return M
