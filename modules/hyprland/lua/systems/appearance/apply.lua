--- Appearance: apply decoration profiles to Hyprland.

local M = {}

local SHADOW = {
  enabled = true,
  range = 28,
  render_power = 3,
  color = 0x890a0a0a,
}

-- What each profile sets. A profile with an effect on sets all of its values,
-- so switching back restores them.
local PROFILES = {
  battery = {
    decoration = {
      blur = { enabled = false },
      shadow = { enabled = false },
    },
  },
  laptop = {
    decoration = {
      blur = { enabled = false },
      shadow = SHADOW,
    },
  },
  desktop = {
    decoration = {
      shadow = SHADOW,
      blur = {
        enabled = true,

        brightness = 0.8,
        contrast = 2,
        noise = 0,
        vibrancy = 0.35,
        vibrancy_darkness = 0.5,

        passes = 2,
        size = 10,
        special = false,
      },
    },
  },
}

M.PROFILES = PROFILES

---@param actions { kind: string, profile: string }[]
---@param host? table  the Hyprland API, defaults to the global `hl`
function M.apply(actions, host)
  host = host or hl

  for _, action in ipairs(actions) do
    local profile = action.kind == "decoration" and PROFILES[action.profile]
    if not profile then
      error("appearance.apply: unknown action " .. tostring(action.kind) .. " " .. tostring(action.profile))
    end
    host.config(profile)
  end
end

return M
