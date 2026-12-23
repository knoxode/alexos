--- Autostart: apply actions to Hyprland.

local M = {}

---@param actions { kind: string, command: string, workspace?: string }[]
---@param host? table  the Hyprland API, defaults to the global `hl`
function M.apply(actions, host)
  host = host or hl

  for _, action in ipairs(actions) do
    if action.kind == "shell" then
      host.exec_cmd(action.command)
    elseif action.kind == "launch" then
      if action.workspace then
        host.exec_cmd(action.command, { workspace = action.workspace })
      else
        host.exec_cmd(action.command)
      end
    else
      error("autostart.apply: unknown action kind " .. tostring(action.kind))
    end
  end
end

--- Stop the session target when Hyprland exits. This runs synchronously: the
--- compositor is about to go away, so the stop has to finish first.
---
---@param run? fun(command: string)  defaults to os.execute
function M.shutdown(run)
  (run or os.execute)("systemctl --user stop hyprland-session.target && sleep 0.1")
end

return M
