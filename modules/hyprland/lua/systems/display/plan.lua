--- Display: choose each monitor's mode, position and scale. Pure functions.
---
--- Actions:
---   { kind = "monitor", output = "DP-1", mode = "3840x2160@60.000",
---     position = "auto-right", scale = 2 }

local ops = require("core.ops")

local M = {}

--- Refresh rate ceiling on battery, so the panel does not run at its maximum.
local BATTERY_MAX_REFRESH = 60.01

--- Refresh rates differ by float noise between what Hyprland reports live
--- (143.99899) and what the mode list says (143.999).
local REFRESH_TOLERANCE = 0.01

--- Position: the internal panel (or a lone monitor) goes first; others to its right.
---
---@param monitor ctx.Monitor
---@param count integer
---@return string
local function position(monitor, count)
  if count == 1 or monitor.name == "eDP-1" then
    return "auto"
  end
  return "auto-right"
end

--- Scale 2 for 4K-class panels, 1 otherwise.
---
---@param mode { height: integer }
---@return integer
local function scale(mode)
  return mode.height >= 2160 and 2 or 1
end

--- The mode with the most pixels (then the highest refresh) between 720p and
--- 2160p and within the refresh ceiling.
---
---@param monitor ctx.Monitor
---@param max_refresh number
---@return { width: integer, height: integer, refresh_rate: number }|nil
local function best_mode(monitor, max_refresh)
  local best = nil

  for _, mode in ipairs(monitor.available_modes) do
    local fits = mode.refresh_rate <= max_refresh and mode.height >= 720 and mode.height <= 2160

    if fits then
      if not best then
        best = mode
      else
        local pixels = mode.height * mode.width
        local best_pixels = best.height * best.width
        if pixels > best_pixels or (pixels == best_pixels and mode.refresh_rate > best.refresh_rate) then
          best = mode
        end
      end
    end
  end

  return best
end

--- Is the monitor already showing this mode, at this scale, in this place?
--- Re-sending an identical modeset still makes the panel blank and relight,
--- so an action for a monitor that already matches is not worth sending.
---
--- Compared against the live monitor, not the last apply: a hotplug or an
--- outside change can reset a monitor, and that must still be corrected.
--- Anything not known (a field missing) counts as "not matching". Only
--- position "auto" is checked, as the origin; "auto-right" is always
--- re-sent, because where it resolves depends on its neighbours.
---
---@param monitor ctx.Monitor
---@param mode { width: integer, height: integer, refresh_rate: number }
---@param want_scale number
---@param want_position string
---@return boolean
local function in_place(monitor, mode, want_scale, want_position)
  if monitor.width ~= mode.width or monitor.height ~= mode.height then
    return false
  end
  if not monitor.refresh_rate or math.abs(monitor.refresh_rate - mode.refresh_rate) >= REFRESH_TOLERANCE then
    return false
  end
  if monitor.scale ~= want_scale then
    return false
  end
  return want_position == "auto" and monitor.x == 0 and monitor.y == 0
end

--- Modes for every monitor. One or two monitors only; with none, or more
--- than two, nothing is planned and Hyprland keeps its own choices.
---
---@param ctx ctx.Context
---@return { kind: string, output: string, mode: string, position: string, scale: integer }[]
function M.modes(ctx)
  local count = #ctx.monitors

  if count == 0 or count > 2 then
    ops.debug("skipping monitor configuration: only 1-2 monitors are supported", { count = count })
    return {}
  end

  local max_refresh = ctx.on_AC and math.huge or BATTERY_MAX_REFRESH
  local actions = {}

  for _, monitor in ipairs(ctx.monitors) do
    local mode = best_mode(monitor, max_refresh)

    if mode then
      local action = {
        kind = "monitor",
        output = monitor.name,
        -- Always pass the mode explicitly: omitting it could fall back to
        -- Hyprland's "preferred" default.
        mode = string.format("%dx%d@%.3f", mode.width, mode.height, mode.refresh_rate),
        position = position(monitor, count),
        scale = scale(mode),
      }
      if in_place(monitor, mode, action.scale, action.position) then
        ops.debug("monitor already in place, not re-sending", { output = monitor.name, mode = action.mode })
      else
        actions[#actions + 1] = action
      end
    else
      ops.warn("no valid mode, leaving the monitor at Hyprland's defaults", { output = monitor.name })
    end
  end

  return actions
end

return M
