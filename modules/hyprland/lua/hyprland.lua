require("special_terminal")
require("binds")
require("settings.appearance")
require("rules")
require("devices")
require("settings.layouts")
require("settings.misc")
require("settings.animations")
require("settings.env")
require("settings.gpu")

local Events = require("events")
local policy = require("policy")

Events.register()

local ipc = require("core.ipc")
ipc.install()
ipc.publish()

-- Declarative monitor rules from the host policy.
require("systems.display").apply_rules(policy.monitor_rules)

-- The chosen modes too, so a reload does not reset the monitors first.
Events.declare_monitors()

-- Stale-workspace repair also stops apps restoring a stale initial workspace.
if policy.repair_stale then
  hl.config({
    misc = {
      initial_workspace_tracking = 0,
    },
  })
end

require("settings.render")
require("workspace_rules")
