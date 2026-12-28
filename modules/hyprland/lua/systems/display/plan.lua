--- Display: choose each monitor's mode, position and scale. Pure functions.
---
--- Actions:
---   { kind = "monitor", output = "DP-1", mode = "3840x2160@60.000",
---     position = "auto-right", scale = 2 }
---
--- Where nothing is saved this is the original behaviour: one or two monitors,
--- the mode with the most pixels within the refresh ceiling, the internal panel
--- first and the rest "auto-right". Saved preferences (lib/layouts.lua) change
--- three things, and only for what they name:
---   - a monitor's saved mode and scale replace the automatic ones
---   - a saved setup for the connected monitors gives explicit positions
---     ("1920x0"), for any number of monitors
---   - monitors the setup does not place go to the right of those it does

local ops = require("core.ops")
local layouts = require("lib.layouts")

local M = {}

--- Refresh rate ceiling on battery, so the panel does not run at its maximum.
local BATTERY_MAX_REFRESH = 60.01

--- Refresh rates differ by float noise between what Hyprland reports live
--- (143.99899) and what the mode list says (143.999).
local REFRESH_TOLERANCE = 0.01

--- Scales differ by float noise too.
local SCALE_TOLERANCE = 0.001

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
--- 2160p and within the refresh ceiling. With a size, only modes of that size.
---
---@param monitor ctx.Monitor
---@param max_refresh number
---@param size? { width: integer, height: integer }
---@return { width: integer, height: integer, refresh_rate: number }|nil
local function best_mode(monitor, max_refresh, size)
  local best = nil

  for _, mode in ipairs(monitor.available_modes) do
    local fits
    if size then
      fits = mode.width == size.width and mode.height == size.height
    else
      fits = mode.height >= 720 and mode.height <= 2160
    end

    if fits and mode.refresh_rate <= max_refresh then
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

--- The mode a monitor lists that matches a saved one ("2560x1440@60"): the
--- same size, and the nearest refresh rate within half a hertz. Without a
--- refresh rate, the highest one for that size.
---
---@param monitor ctx.Monitor
---@param text string
---@return { width: integer, height: integer, refresh_rate: number }|nil
function M.saved_mode(monitor, text)
  local w, h, r = layouts.parse_mode(text)
  if not w then
    return nil
  end

  local best
  for _, mode in ipairs(monitor.available_modes) do
    if mode.width == w and mode.height == h then
      if not r then
        if not best or mode.refresh_rate > best.refresh_rate then
          best = mode
        end
      else
        local gap = math.abs(mode.refresh_rate - r)
        if gap < layouts.REFRESH_TOLERANCE and (not best or gap < math.abs(best.refresh_rate - r)) then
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
--- Anything not known (a field missing) counts as "not matching". Position
--- "auto" is checked as the origin and "1920x0" as those coordinates;
--- "auto-right" is always re-sent, because where it resolves depends on its
--- neighbours.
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
  if not monitor.scale or math.abs(monitor.scale - want_scale) >= SCALE_TOLERANCE then
    return false
  end
  if want_position == "auto" then
    return monitor.x == 0 and monitor.y == 0
  end
  local x, y = want_position:match("^(-?%d+)x(-?%d+)$")
  return x ~= nil and monitor.x == tonumber(x) and monitor.y == tonumber(y)
end

---@class display.Choice
---@field monitor ctx.Monitor
---@field mode { width: integer, height: integer, refresh_rate: number }|nil
---@field scale number|nil
---@field saved boolean  the monitor has a saved mode it offers
---@field limit number|nil  the refresh rate ceiling that holds for it now

--- What each monitor will run at: its saved mode and scale where it has them,
--- the automatic choice otherwise. The battery refresh ceiling holds for a
--- saved mode too: it keeps its size and gets the highest refresh rate allowed.
---
---@param ctx ctx.Context
---@return display.Choice[]
function M.choose(ctx)
  local max_refresh = ctx.on_AC and math.huge or BATTERY_MAX_REFRESH
  local db = ctx.layouts
  local choices = {}

  for _, monitor in ipairs(ctx.monitors) do
    local device = db and db.monitors[monitor.key] or {}
    local mode, saved = nil, false

    if device.mode then
      mode = M.saved_mode(monitor, device.mode)
      if mode then
        saved = true
        if mode.refresh_rate > max_refresh then
          -- A monitor with nothing under the ceiling keeps its saved mode.
          mode = best_mode(monitor, max_refresh, mode) or best_mode(monitor, max_refresh) or mode
        end
      else
        ops.warn("saved mode is not offered by the monitor, using the automatic one", { output = monitor.name, saved = device.mode })
      end
    end
    mode = mode or best_mode(monitor, max_refresh)

    choices[#choices + 1] = {
      monitor = monitor,
      mode = mode,
      scale = mode and (device.scale or scale(mode)) or nil,
      saved = saved,
      -- Not for a monitor that kept its saved mode for want of a slower one.
      limit = not ctx.on_AC and mode and mode.refresh_rate <= max_refresh and max_refresh or nil,
    }
  end

  return choices
end

--- The size each monitor takes up on the desktop (its mode divided by its
--- scale), for arranging. A monitor with no usable mode counts as what it is
--- showing now.
---
---@param choices display.Choice[]
---@return layouts.Item[]
function M.items(choices)
  local items = {}
  for _, choice in ipairs(choices) do
    local width = choice.mode and choice.mode.width or choice.monitor.width or 1920
    local height = choice.mode and choice.mode.height or choice.monitor.height or 1080
    local factor = choice.scale or choice.monitor.scale or 1
    items[#items + 1] = {
      desc = choice.monitor.key,
      name = choice.monitor.name,
      w = math.floor(width / factor + 0.5),
      h = math.floor(height / factor + 0.5),
    }
  end
  return items
end

--- The setup saved for what is connected, if there is one and the monitors can
--- be told apart.
---
---@param ctx ctx.Context
---@return layouts.Setup? setup
---@return "exact"|"base"|nil how
function M.setup(ctx)
  if not ctx.layouts or #ctx.layouts.setups == 0 then
    return nil, nil
  end
  local descs = {}
  for _, monitor in ipairs(ctx.monitors) do
    descs[#descs + 1] = monitor.key
  end
  if layouts.ambiguous(descs) then
    ops.warn("monitors cannot be told apart by description: saved arrangements are not used")
    return nil, nil
  end
  return layouts.find_setup(ctx.layouts, descs)
end

--- Modes for every monitor. Without a saved setup: one or two monitors only;
--- with none, or more than two, nothing is planned and Hyprland keeps its own
--- choices.
---
---@param ctx ctx.Context
---@param opts? { force: boolean }  force: also plan monitors that already match (see systems.display declare)
---@return { kind: string, output: string, mode: string, position: string, scale: number }[] actions
---@return table<string, number> limits  the refresh rate ceiling of each output that has one
function M.modes(ctx, opts)
  local count = #ctx.monitors
  if count == 0 then
    return {}, {}
  end

  local setup, how = M.setup(ctx)
  if count > 2 and not setup then
    ops.debug("skipping monitor configuration: only 1-2 monitors are supported", { count = count })
    return {}, {}
  end

  local choices = M.choose(ctx)

  -- explicit positions from the saved setup
  local places = {}
  if setup then
    local items = M.items(choices)
    local placed, problems = layouts.arrange(items, setup.layout)
    for _, problem in ipairs(problems) do
      ops.warn("saved arrangement has a problem", { kind = problem.kind, monitor = problem.desc, other = problem.other })
    end
    for _, item in ipairs(items) do
      places[item.name] = string.format("%dx%d", placed[item.desc].x, placed[item.desc].y)
    end
    ops.debug("using a saved setup", { how = how, monitors = count })
  end

  local actions, limits = {}, {}
  for _, choice in ipairs(choices) do
    local monitor, mode = choice.monitor, choice.mode
    limits[monitor.name] = choice.limit

    if mode then
      local action = {
        kind = "monitor",
        output = monitor.name,
        -- Always pass the mode explicitly: omitting it could fall back to
        -- Hyprland's "preferred" default.
        mode = string.format("%dx%d@%.3f", mode.width, mode.height, mode.refresh_rate),
        position = places[monitor.name] or position(monitor, count),
        scale = choice.scale,
      }
      if not (opts and opts.force) and in_place(monitor, mode, action.scale, action.position) then
        ops.debug("monitor already in place, not re-sending", { output = monitor.name, mode = action.mode })
      else
        actions[#actions + 1] = action
      end
    else
      ops.warn("no valid mode, leaving the monitor at Hyprland's defaults", { output = monitor.name })
    end
  end

  return actions, limits
end

return M
