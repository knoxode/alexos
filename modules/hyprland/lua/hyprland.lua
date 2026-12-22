require("special_terminal")
require("binds")
require("appearance")
require("rules")
require("devices")
require("layouts")
require("misc")
require("animations")
require("env")
require("gpu")

local Events = require("events")
local policy = require("policy")

Events.register()

-- Declarative monitor rules from the host policy.
require("systems.display").apply_rules(policy.monitor_rules)

-- Stale-workspace repair also stops apps restoring a stale initial workspace.
if policy.repair_stale then
  hl.config({
    misc = {
      initial_workspace_tracking = 0,
    },
  })
end

require("render")
require("workspace_rules")
