-- Smoke test: load the whole config (hyprland.lua and everything it
-- requires) against a permissive fake of Hyprland. It catches a misnamed
-- module, a bad require path or a syntax error anywhere in the load chain.
-- It does not check that settings are right, only that the config loads.
--
--   lua modules/hyprland/tests/config_smoke_test.lua

package.path = "modules/hyprland/lua/?.lua;modules/hyprland/lua/?/init.lua;" .. package.path

-- The files Nix generates (host.lua, devices.lua).
package.preload["host"] = function()
  return {
    hostname = "nomad",
    latitude = 51.75,
    longitude = -1.25,
    policy = {
      primary = "internal",
      repair_stale = true,
      dynamic_monitors = true,
      automatic_brightness = true,
      monitor_rules = { { output = "desc:Example", mode = "highrr", position = "auto", scale = 1 } },
    },
  }
end
package.preload["devices"] = function()
  return true
end

-- A fake `hl` where every function exists and returns something usable.
local calls = {}

local function proxy(path)
  return setmetatable({}, {
    __index = function(_, key)
      return proxy(path .. "." .. tostring(key))
    end,
    __call = function(_, ...)
      calls[#calls + 1] = path
      return proxy(path .. "()")
    end,
  })
end

local handlers = {}
local binds = {} -- key chord -> what it runs, for the binds worth checking

_G.hl = proxy("hl")
rawset(_G, "hl", setmetatable({
  on = function(event, fn)
    handlers[#handlers + 1] = event
  end,
  get_monitors = function()
    return {}
  end,
  -- Record each bind and, for exec_cmd, the command, so a misspelt id shows.
  bind = function(keys, dispatcher)
    binds[keys] = dispatcher
    calls[#calls + 1] = "hl.bind"
    return proxy("hl.bind()")
  end,
  dsp = setmetatable({
    exec_cmd = function(command)
      return { exec = command }
    end,
  }, {
    __index = function(_, key)
      return proxy("hl.dsp." .. tostring(key))
    end,
  }),
}, {
  __index = function(_, key)
    return proxy("hl." .. key)
  end,
}))

local ok, err = pcall(dofile, "modules/hyprland/lua/hyprland.lua")

if not ok then
  print("FAIL config does not load:\n     " .. tostring(err))
  os.exit(1)
end

local registered = {}
for _, event in ipairs(handlers) do
  registered[event] = (registered[event] or 0) + 1
end

local expected = { "hyprland.start", "monitor.added", "monitor.removed", "workspace.active", "config.reloaded" }
for _, event in ipairs(expected) do
  if not registered[event] then
    print("FAIL event handler missing: " .. event)
    os.exit(1)
  end
end

if not _G.OnBatteryHook or not _G.OnACHook then
  print("FAIL Noctalia hooks (OnBatteryHook/OnACHook) are not defined")
  os.exit(1)
end

local monitor_rules = 0
for _, path in ipairs(calls) do
  if path == "hl.monitor" then
    monitor_rules = monitor_rules + 1
  end
end
if monitor_rules < 1 then
  print("FAIL the policy's monitor rule was not applied at load")
  os.exit(1)
end

local panel_bind = binds["SUPER + M"]
if type(panel_bind) ~= "table" or panel_bind.exec ~= "noctalia msg panel-toggle alexos/hypr-layout:layout" then
  print("FAIL SUPER + M does not open the monitor layout panel: " .. tostring(panel_bind and panel_bind.exec))
  os.exit(1)
end

-- No `screenshot` in this host.lua: the default tool.
for keys, command in pairs({
  ["SUPER + SHIFT + S"] = "noctalia msg screenshot-region",
  ["SUPER + SHIFT + ALT + S"] = "noctalia msg screenshot-region --annotate",
}) do
  local bind = binds[keys]
  if type(bind) ~= "table" or bind.exec ~= command then
    print(string.format("FAIL %s does not run %q: %s", keys, command, tostring(bind and bind.exec)))
    os.exit(1)
  end
end

print(string.format("config loads: %d Hyprland calls, %d event handlers, hooks defined, %d declarative monitor rule(s)", #calls, #handlers, monitor_rules))
print("1 passed, 0 failed")
