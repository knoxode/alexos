--- Power: apply actions to the system.

local M = {}

local PROFILES = { ["performance"] = true, ["power-saver"] = true }

---@param actions { kind: string, profile: string }[]
---@param host? table  the Hyprland API, defaults to the global `hl`
function M.apply(actions, host)
  host = host or hl

  for _, action in ipairs(actions) do
    if action.kind == "powerprofile" and PROFILES[action.profile] then
      host.exec_cmd("powerprofilesctl set " .. action.profile)
    else
      error("power.apply: cannot apply " .. tostring(action.kind) .. " " .. tostring(action.profile))
    end
  end
end

return M
