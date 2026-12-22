--- Sunrise and sunset, and the brightness window derived from them.
---
--- times() does the network lookup (a blocking curl, at most once a day, and
--- not retried for an hour after a failure). effective() is pure: given the
--- times and the current time it returns the window brightness should follow.

local ops = require("core.ops")
local host = require("host")

local M = {}

local cached_sun = nil
local cached_date = nil

-- Time of the last failed fetch. Failed lookups are not retried for an hour
-- so the curl pipeline does not run on every event while offline.
local last_failure = 0

local RETRY_INTERVAL = 60 * 60

--- Fetch today's sunrise and sunset as epoch seconds.
---
---@param latitude number
---@param longitude number
---@param date string  YYYY-MM-DD
---@return integer|nil sunrise
---@return integer|nil sunset
function M.fetch(latitude, longitude, date)
  local cmd = string.format(
    [[
    curl -fsS --connect-timeout 3 --max-time 5 \
      "https://api.sunrise-sunset.org/json?lat=%s&lng=%s&date=%s&formatted=0" |
    jq -r 'if .status == "OK" then .results | .sunrise, .sunset else empty end' |
    while read -r time; do date -d "$time" +%%s; done
  ]],
    latitude,
    longitude,
    date
  )

  local handle = io.popen(cmd)
  if not handle then
    return nil, nil
  end

  local sunrise = tonumber(handle:read("*l"))
  local sunset = tonumber(handle:read("*l"))
  handle:close()

  return sunrise, sunset
end

--- Today's sun times, cached for the day.
---
---@param now integer  epoch seconds
---@param fetch? fun(latitude: number, longitude: number, date: string): integer|nil, integer|nil
---@return { sunrise: integer, sunset: integer }|nil
function M.times(now, fetch)
  if now - last_failure < RETRY_INTERVAL then
    return nil
  end

  local today = os.date("%Y-%m-%d", now)

  if cached_sun and cached_date == today then
    return cached_sun
  end

  -- Coordinates come from the Nix-generated host.lua.
  local sunrise, sunset = (fetch or M.fetch)(host.latitude, host.longitude, today)

  if not sunrise or not sunset then
    last_failure = now
    ops.debug("sun times: lookup failed", { retry_after_seconds = RETRY_INTERVAL })
    return nil
  end

  cached_sun = { sunrise = sunrise, sunset = sunset }
  cached_date = today

  return cached_sun
end

--- The window brightness follows: 06:00 to 22:00, widened for an earlier
--- sunrise or a later sunset.
---
---@param sun { sunrise: integer, sunset: integer }|nil
---@param now integer
---@return integer|nil start_time
---@return integer|nil end_time
function M.effective(sun, now)
  if not sun then
    return nil, nil
  end

  local day = os.date("*t", now)

  local start_time = os.time({ year = day.year, month = day.month, day = day.day, hour = 6, min = 0, sec = 0 })
  local end_time = os.time({ year = day.year, month = day.month, day = day.day, hour = 22, min = 0, sec = 0 })

  return math.min(sun.sunrise, start_time), math.max(sun.sunset, end_time)
end

--- Forget the cache and failure state (tests).
function M.reset()
  cached_sun, cached_date, last_failure = nil, nil, 0
end

return M
