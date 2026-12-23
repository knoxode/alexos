--- Sunrise and sunset, and the brightness window derived from them.
---
--- times() never waits for the network. Hyprland gives a Lua callback a few
--- milliseconds (50 for an event, 250 for `hyprctl eval`) and a lookup takes
--- seconds, even tens of them when a network half works. So the lookup is a
--- separate process, `aos hypr sun fetch`, started with hl.exec_cmd (which
--- returns at once), and it leaves its answer in a file, sun.json. times() only
--- reads that file, and when there is nothing for today it starts the process
--- and answers nil for now: effective() then gives no window and brightness uses
--- its default. The next call after the file appears has the real times.
---
--- effective() is pure: given the times and the current time it returns the
--- window brightness should follow.

local ops = require("core.ops")
local state = require("core.state")
local host = require("host")

local M = {}

local FILE = "sun.json"

-- Today's times once read, so the file is not opened on every call.
local cached_sun = nil
local cached_date = nil

-- When the background lookup was last started by this Lua state. The file's own
-- `tried` time outlives a reload; this covers the moments before the lookup has
-- written anything.
local last_start = 0

--- A lookup is not started again within this long of the last one, whether it
--- worked or not.
local RETRY_INTERVAL = 60 * 60

--- Start the lookup in the background. Returns at once.
---
---@param latitude number
---@param longitude number
local function start_lookup(latitude, longitude)
  hl.exec_cmd(string.format("aos hypr sun fetch %s %s", tostring(latitude), tostring(longitude)))
end

--- Today's sun times, from the file the background lookup keeps.
---
---@param now integer  epoch seconds
---@param io? { read?: fun(): table|nil, start?: fun(latitude: number, longitude: number) }  tests
---@return { sunrise: integer, sunset: integer }|nil
function M.times(now, io)
  local today = os.date("%Y-%m-%d", now)

  if cached_sun and cached_date == today then
    return cached_sun
  end

  local data = (io and io.read or function()
    return (state.read(FILE))
  end)()

  if data and data.date == today and type(data.sunrise) == "number" and type(data.sunset) == "number" then
    cached_sun = { sunrise = data.sunrise, sunset = data.sunset }
    cached_date = today
    return cached_sun
  end

  local tried = data and type(data.tried) == "number" and data.tried or 0
  if now - tried >= RETRY_INTERVAL and now - last_start >= RETRY_INTERVAL then
    last_start = now
    ops.debug("sun times: starting the lookup in the background", { retry_after_seconds = RETRY_INTERVAL })
    ;(io and io.start or start_lookup)(host.latitude, host.longitude)
  end

  return nil
end

--- The window brightness follows: 06:00 to 22:00, widened for an earlier
--- sunrise or a later sunset. With no sun times (none yet, or the lookup
--- failed) it is the plain 06:00 to 22:00. It is never "no window": that would
--- mean the minimum brightness all day.
---
---@param sun { sunrise: integer, sunset: integer }|nil
---@param now integer
---@return integer start_time
---@return integer end_time
function M.effective(sun, now)
  local day = os.date("*t", now)

  local start_time = os.time({ year = day.year, month = day.month, day = day.day, hour = 6, min = 0, sec = 0 })
  local end_time = os.time({ year = day.year, month = day.month, day = day.day, hour = 22, min = 0, sec = 0 })

  if not sun then
    return start_time, end_time
  end

  return math.min(sun.sunrise, start_time), math.max(sun.sunset, end_time)
end

--- Forget what was read and when a lookup was last started (tests).
function M.reset()
  cached_sun, cached_date, last_start = nil, nil, 0
end

return M
