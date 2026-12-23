--- State files: small JSON files the config keeps in its state directory
--- (~/.local/state/hypr), so what the user chose survives a reload or a reboot.
---
--- Reading is strict (core/json) and never raises: a file that is missing is
--- fine, one that is broken is reported, and the caller decides what to do.
--- Writing replaces the file in one rename, so a reader (the `aos hypr`
--- commands, a Noctalia button) never sees half a file.

local ops = require("core.ops")
local json = require("core.json")

local M = {}

--- Where a state file lives.
---
---@param name string  a file name such as "automation.json"
---@return string
function M.path(name)
  return ops.state_dir() .. "/" .. name
end

--- Read and decode a state file.
---
---@param name string
---@return table? value  nil when the file is missing or broken
---@return string? err   nil when it is missing (that is not an error), else why it is broken
function M.read(name)
  local file = io.open(M.path(name), "r")
  if not file then
    return nil, nil
  end
  local text = file:read("a")
  file:close()

  local value, err = json.decode(text)
  if err then
    return nil, err
  end
  -- A state file is an object. (A list decodes to a table with entries 1..n.)
  if type(value) ~= "table" or #value > 0 then
    return nil, "expected an object"
  end
  return value, nil
end

--- Write a state file, replacing it atomically. A failure is reported, never
--- raised: losing a state file must not break the config.
---
---@param name string
---@param value table
---@return boolean written
function M.write(name, value)
  return M.write_path(M.path(name), value)
end

--- Write JSON to any path, replacing it atomically. `write` is this for the
--- state directory; the IPC registry uses it with its own path.
---
---@param path string
---@param value table
---@return boolean written
function M.write_path(path, value)
  local tmp = path .. ".tmp"

  local file = io.open(tmp, "w")
  if not file then
    os.execute("mkdir -p '" .. (path:match("^(.*)/[^/]*$") or ".") .. "'")
    file = io.open(tmp, "w")
  end
  if not file then
    return false
  end

  file:write(json.encode(value), "\n")
  file:close()
  return os.rename(tmp, path) and true or false
end

return M
