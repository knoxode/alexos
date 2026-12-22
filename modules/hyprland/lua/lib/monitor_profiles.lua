--- The saved monitor arrangements, kept in `monitors.json` (see lib/layouts.lua
--- for what is in it). Read when the config loads, written when it changes.
---
--- A file that is broken, or means something this code does not understand, is
--- ignored whole and said so in the log: a bad file can never keep the config
--- from loading, and nothing is ever acted on half-understood.

local ops = require("core.ops")
local state = require("core.state")
local layouts = require("lib.layouts")

local M = {}

local FILE = "monitors.json"

local db = layouts.empty()

--- What is saved now.
---
---@return layouts.Db
function M.get()
  return db
end

--- Read the file: called when the config loads.
---
---@return layouts.Db
function M.load()
  db = layouts.empty()

  local data, err = state.read(FILE)
  if err then
    ops.warn("monitors: " .. FILE .. " ignored: " .. err)
    return db
  end
  if data then
    local checked, bad = layouts.check(data)
    if bad then
      ops.warn("monitors: " .. FILE .. " ignored: " .. bad)
    else
      db = checked
    end
  end
  return db
end

--- Keep a new database, and write it. A failure to write is logged, not raised:
--- what was set still holds until the next reload.
---
---@param new layouts.Db
---@return boolean written
function M.replace(new)
  db = new
  if not state.write(FILE, db) then
    ops.warn("monitors: could not write " .. state.path(FILE))
    return false
  end
  return true
end

--- Forget what is in memory (not the file). For tests.
function M.reset()
  db = layouts.empty()
end

return M
