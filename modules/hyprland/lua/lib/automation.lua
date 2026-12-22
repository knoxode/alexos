--- Automation switches: a way to tell the config "leave this alone for now".
---
--- Brightness and power profiles follow the time of day and the power source.
--- Sometimes that is wrong (a presentation, a dark room at noon, a benchmark),
--- so each can be paused: until resumed, or for a set time. While a system is
--- paused it plans nothing and sets nothing; whatever was last set stays. When
--- it is resumed, or the time runs out, it is applied again straight away.
---
--- The switches live in a state file (`automation.json`), so a pause survives a
--- config reload and a reboot. The file is also what a status button reads:
---
---   { "brightness": { "paused": false },
---     "power": { "paused": true, "since": 1797950000, "until": 1797957200 } }
---
--- `until` is missing for a pause with no end. The file is for reading; the way
--- in is the `automation.pause` / `automation.resume` entry points, because
--- they also log, set the timer and apply the system again.

local ops = require("core.ops")
local state = require("core.state")

local M = {}

--- The systems that can be paused, in the order they are listed.
M.TARGETS = { "brightness", "power" }

--- The longest timed pause. (A pause with no time has no limit.)
M.MAX_SECONDS = 7 * 24 * 3600

--- The clock, in seconds. A field so tests can move time.
M.clock = os.time

local FILE = "automation.json"

local UNITS = { s = 1, m = 60, h = 3600, d = 86400 }

--- target -> { since = number, until = number? } for what is paused now.
local paused = {}

local function is_target(name)
  for _, target in ipairs(M.TARGETS) do
    if target == name then
      return true
    end
  end
  return false
end

--- "30m" -> 1800. The same shapes `aos hypr logs --since` takes.
---
---@param text string  a number and one of s, m, h, d: "90s", "30m", "2h", "1d"
---@return integer? seconds
---@return string? err
function M.parse_duration(text)
  local count, unit = tostring(text):match("^(%d+)([smhd])$")
  if not count then
    return nil, string.format("duration must look like 30m, 2h or 1d, got %q", tostring(text))
  end
  local seconds = tonumber(count) * UNITS[unit]
  if seconds <= 0 then
    return nil, "duration must be more than zero"
  end
  if seconds > M.MAX_SECONDS then
    return nil, "a timed pause is at most 7d (leave the duration out to pause until resumed)"
  end
  return seconds, nil
end

--- "all" or one system, as a list of systems.
---
---@param name string
---@return string[]
function M.resolve(name)
  if name == "all" then
    return { table.unpack(M.TARGETS) }
  end
  if not is_target(name) then
    error(string.format("automation: unknown target %q (use %s or all)", tostring(name), table.concat(M.TARGETS, ", ")), 0)
  end
  return { name }
end

--- The state as the file shows it.
---
---@return table
function M.snapshot()
  local out = {}
  for _, target in ipairs(M.TARGETS) do
    local entry = paused[target]
    if entry then
      out[target] = { paused = true, since = entry.since, ["until"] = entry["until"] }
    else
      out[target] = { paused = false }
    end
  end
  return out
end

--- Write the file. A failure is logged, never raised.
function M.publish()
  if not state.write(FILE, M.snapshot()) then
    ops.warn("automation: could not write " .. state.path(FILE))
  end
end

--- Why a decoded file is not usable, or nil if it is.
local function problem(data)
  for _, target in ipairs(M.TARGETS) do
    local entry = data[target]
    if entry ~= nil then
      if type(entry) ~= "table" or type(entry.paused) ~= "boolean" then
        return target .. ": paused must be true or false"
      end
      if entry.paused then
        if entry.since ~= nil and type(entry.since) ~= "number" then
          return target .. ": since must be a number"
        end
        if entry["until"] ~= nil and type(entry["until"]) ~= "number" then
          return target .. ": until must be a number"
        end
      end
    end
  end
  return nil
end

--- Read the file: called when the config loads. A file that is broken is
--- ignored whole (nothing paused) and said so in the log, so a bad file can
--- never keep the config from loading. A pause whose time ran out while the
--- config was not running is dropped, and the file rewritten to say so.
---
---@return string[] expired  the systems whose pause ended while nothing was running
function M.load()
  paused = {}
  local expired = {}

  local data, err = state.read(FILE)
  if err then
    ops.warn("automation: " .. FILE .. " ignored: " .. err)
  elseif data then
    local bad = problem(data)
    if bad then
      ops.warn("automation: " .. FILE .. " ignored: " .. bad)
    else
      local now = M.clock()
      for _, target in ipairs(M.TARGETS) do
        local entry = data[target]
        if entry and entry.paused then
          local ends = entry["until"]
          if ends and ends <= now then
            expired[#expired + 1] = target
          else
            paused[target] = { since = entry.since or now, ["until"] = ends }
          end
        end
      end
    end
  end

  M.publish()
  return expired
end

--- Whether a system is paused now. A pause whose time has run out counts as
--- over even before `expire` has cleaned it up.
---
---@param target string
---@return boolean paused
---@return integer? until  when it ends, if it has an end
function M.is_paused(target)
  local entry = paused[target]
  if not entry then
    return false, nil
  end
  local ends = entry["until"]
  if ends and ends <= M.clock() then
    return false, nil
  end
  return true, ends
end

--- Pause systems. Pausing one that is already paused changes its time.
---
---@param targets string[]
---@param seconds? integer  how long; nil pauses until resumed
function M.pause(targets, seconds)
  local now = M.clock()
  for _, target in ipairs(targets) do
    paused[target] = { since = now, ["until"] = seconds and (now + seconds) or nil }
  end
  M.publish()
end

--- Resume systems.
---
---@param targets string[]
---@return string[] resumed  the ones that were paused
function M.resume(targets)
  local resumed = {}
  for _, target in ipairs(targets) do
    if paused[target] then
      paused[target] = nil
      resumed[#resumed + 1] = target
    end
  end
  M.publish()
  return resumed
end

--- Drop the pauses whose time has run out.
---
---@return string[] expired
function M.expire()
  local expired = {}
  local now = M.clock()
  for _, target in ipairs(M.TARGETS) do
    local entry = paused[target]
    if entry and entry["until"] and entry["until"] <= now then
      paused[target] = nil
      expired[#expired + 1] = target
    end
  end
  if #expired > 0 then
    M.publish()
  end
  return expired
end

--- Seconds until the soonest timed pause ends, or nil if none will.
---
---@return integer?
function M.next_expiry()
  local soonest
  for _, entry in pairs(paused) do
    local ends = entry["until"]
    if ends and (not soonest or ends < soonest) then
      soonest = ends
    end
  end
  return soonest and math.max(1, soonest - M.clock()) or nil
end

--- Forget everything in memory (not the file). For tests.
function M.reset()
  paused = {}
  M.clock = os.time
end

return M
