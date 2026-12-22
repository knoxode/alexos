--- The appearance system.
---
---   debug file:   appearance.apply dryrun   # decide and log, change nothing

local ops = require("core.ops")
local pipeline = require("core.pipeline")
local plan = require("systems.appearance.plan")
local applier = require("systems.appearance.apply")

local M = {}

-- The decoration profile is state: the same profile is not applied twice.
-- (This replaces the old hidden `last_on_battery` variable.) A config reload
-- resets Hyprland's settings, so events invalidate the pipeline on reload.
local submit = pipeline.submitter("appearance", applier.apply, { stateful = { decoration = true } })

---@param ctx ctx.Context
M.update = ops.op("appearance.update", function(ctx)
  return submit(plan.plan(ctx))
end)

return M
