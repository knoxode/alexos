--- The display system.
---
---   debug file:   display.plan.modes debug   # see the chosen modes
---                 display.apply dryrun       # choose and log, change nothing

local ops = require("core.ops")
local pipeline = require("core.pipeline")
local plan = require("systems.display.plan")
local applier = require("systems.display.apply")

local M = {}

-- Not deduplicated against the last apply: a hotplug or outside change can
-- reset a monitor. The plan itself leaves out monitors that already match the
-- live state (see plan.lua), which is what avoids a pointless modeset flicker.
local submit = pipeline.submitter("display", applier.apply)

local plan_modes = ops.op("display.plan.modes", plan.modes)

--- Choose and apply modes for the connected monitors.
---
---@param ctx ctx.Context
M.configure = ops.op("display.configure", function(ctx)
  return submit(plan_modes(ctx))
end)

--- Register the chosen modes while the config loads.
---
--- A reload makes Hyprland forget its monitor settings and re-apply the
--- config's own. With nothing declared for a monitor that means its preferred
--- mode and an automatic scale, a modeset, and only then does `configure` run
--- and set the real choice: a second modeset. Declaring the choice here, as a
--- rule, lets Hyprland apply it once.
---
--- Unlike `configure` this leaves nothing out because "the monitor already
--- matches": the match is about to be wiped, which is the point. It also skips
--- the pipeline, since these are rules and not a change to make now.
---
---@param ctx ctx.Context
M.declare = ops.op("display.declare", function(ctx)
  local actions = plan.modes(ctx, { force = true })
  applier.apply(actions)
  ops.debug("declared monitor rules", { actions = actions })
end)

--- Declarative monitor rules from the host policy. Called while the config
--- loads, so Hyprland re-evaluates them on every reload and matches them
--- against hotplugged outputs, unlike runtime calls that depend on
--- enumeration order.
---
---@param rules table[]  hl.monitor() tables
M.apply_rules = ops.op("display.rules", function(rules)
  for _, rule in ipairs(rules or {}) do
    hl.monitor(rule)
  end
end)

return M
