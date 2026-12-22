--- Reading the machine's power state.

local ops = require("core.ops")

local M = {}

local SUPPLY_DIR = "/sys/class/power_supply"

local function read_line(path)
  local file = io.open(path, "r")
  if not file then
    return nil
  end
  local value = file:read("*l")
  file:close()
  return value
end

--- Whether mains power is connected.
---
---@return boolean|nil  nil when no mains supply reports a state (no battery)
function M.is_on_AC()
  local handle = io.popen("ls -1 " .. SUPPLY_DIR .. " 2>/dev/null")
  if not handle then
    ops.debug("AC detection: cannot list the power supplies")
    return nil
  end

  local found = false
  local online = false

  for name in handle:lines() do
    local path = SUPPLY_DIR .. "/" .. name
    local supply_type = read_line(path .. "/type")
    local status = read_line(path .. "/online")

    ops.trace("power supply", { name = name, type = supply_type, online = status })

    if supply_type == "Mains" then
      if status == "1" then
        online = true
      end
      if status == "0" or status == "1" then
        found = true
      end
    end
  end

  handle:close()

  if not found then
    ops.debug("AC detection: no mains supply reports a state")
    return nil
  end

  ops.debug("AC detection", { on_AC = online })
  return online
end

return M
