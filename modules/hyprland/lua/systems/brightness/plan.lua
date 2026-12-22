--- Brightness: how bright the screens should be now. Pure functions.
---
--- Brightness follows a daily curve: the minimum at night, rising smoothly
--- after the start of the window and falling before its end, to a maximum of
--- 100% on AC or 25% on battery.
---
--- Actions:
---   { kind = "brightness", percent = 63 }

local M = {}

local MAX_AC = 100
local MAX_BATTERY = 25

--- Brightness percentage for a moment in time.
---
---@param on_AC boolean
---@param now integer          epoch seconds
---@param start_time integer|nil  start of the bright window, or nil if unknown
---@param end_time integer|nil
---@return integer percent  1-100
function M.calculate(on_AC, now, start_time, end_time)
  local brightness = 1

  if start_time and end_time and end_time > start_time then
    if now > start_time and now < end_time then
      local transition = math.min(3600, (end_time - start_time) / 2)
      local progress = math.min((now - start_time) / transition, (end_time - now) / transition, 1)
      local intensity = (1 - math.cos(math.pi * progress)) / 2
      local maximum = on_AC and MAX_AC or MAX_BATTERY
      brightness = 1 + (maximum - 1) * intensity
    end
  end

  return math.max(1, math.min(100, math.floor(brightness + 0.5)))
end

---@param ctx ctx.Context
---@param now integer
---@param start_time integer|nil
---@param end_time integer|nil
---@return { kind: string, percent: integer }[]
function M.plan(ctx, now, start_time, end_time)
  return { { kind = "brightness", percent = M.calculate(ctx.on_AC, now, start_time, end_time) } }
end

return M
