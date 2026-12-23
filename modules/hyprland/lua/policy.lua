--- Host policy: the per-host knobs that decide how events behave.
---
--- The values come from modules/hosts/<host>/default.nix through the generated
--- host.lua (alexos.hyprland.policy). This file only supplies defaults
--- for anything the generated file leaves out, so the config still loads
--- against an older host.lua.
---
---   primary              "internal" keeps workspaces 1-5 on eDP-1 when two
---                        monitors are connected; "external" moves them to the
---                        other monitor
---   primary_desc         description prefix of a fixed primary monitor
---                        (wins over `primary`)
---   repair_stale         put a monitor that comes up on an empty,
---                        out-of-range workspace back on its own range
---   dynamic_monitors     choose modes and positions from the monitors present
---   automatic_brightness follow AC/battery and the sun
---   brightness_command   the command that sets the brightness, with {percent}
---                        for the number (default in systems/brightness/plan.lua)
---   monitor_rules        declarative hl.monitor() tables, applied at config load
---   autostart            what to launch with the session: { command, workspace? }
---                        entries, already ordered and with wrappers applied

local host = require("host")

local DEFAULTS = {
  primary = "external",
  primary_desc = nil,
  repair_stale = true,
  dynamic_monitors = true,
  automatic_brightness = true,
  monitor_rules = {},
  autostart = {},
}

local policy = {}

for key, value in pairs(DEFAULTS) do
  policy[key] = value
end

for key, value in pairs(host.policy or {}) do
  policy[key] = value
end

return policy
