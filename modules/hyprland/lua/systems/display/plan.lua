--- Display: choose each monitor's mode, position and scale. Pure functions.
---
--- Actions:
---   { kind = "monitor", output = "DP-1", mode = "3840x2160@60.000",
---     position = "auto-right", scale = 2 }

local ops = require("core.ops")

local M = {}

--- Refresh rate ceiling on battery, so the panel does not run at its maximum.
local BATTERY_MAX_REFRESH = 60.01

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
      actions[#actions + 1] = {
        kind = "monitor",
        output = monitor.name,
        -- Always pass the mode explicitly: omitting it could fall back to
        -- Hyprland's "preferred" default.
        mode = string.format("%dx%d@%.3f", mode.width, mode.height, mode.refresh_rate),
        position = position(monitor, count),
        scale = scale(mode),
      }
    else
      ops.warn("no valid mode, leaving the monitor at Hyprland's defaults", { output = monitor.name })
    end
  end

  return actions
end

return M
