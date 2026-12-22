--- Autostart: what Hyprland launches with the session. Pure functions.
---
--- Actions:
---   { kind = "shell",  command = "..." }
---   { kind = "launch", command = "DiscordCanary", workspace = "special:apps silent" }
---
--- The app list comes from the host policy (alexos.host.hyprland.autostart),
--- so what starts differs per host without touching this file.

local M = {}

-- Make the session's environment visible to systemd and D-Bus services, and
-- (re)start the session target that user services hang off.
local SESSION_COMMAND = "dbus-update-activation-environment --systemd "
  .. "DISPLAY HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY "
  .. "XDG_CURRENT_DESKTOP XDG_SESSION_TYPE "
  .. "&& systemctl --user stop hyprland-session.target "
  .. "&& systemctl --user start hyprland-session.target"

--- Command run when the session starts.
---
---@return { kind: string, command: string }[]
function M.session()
  return { { kind = "shell", command = SESSION_COMMAND } }
end

--- The applications to launch, in the order the policy lists them.
---
---@param ctx ctx.Context
---@return { kind: string, command: string, workspace?: string }[]
function M.apps(ctx)
  local actions = {}

  for _, app in ipairs(ctx.policy.autostart or {}) do
    actions[#actions + 1] = { kind = "launch", command = app.command, workspace = app.workspace }
  end

  return actions
end

return M
