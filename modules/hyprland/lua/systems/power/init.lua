--- The power system.
---
---   debug file:   power.apply dryrun   # decide and log, change nothing

local ops = require("core.ops")
local pipeline = require("core.pipeline")
local plan = require("systems.power.plan")
local applier = require("systems.power.apply")

local M = {}

-- The profile is set on every call, as it always was.
local submit = pipeline.submitter("power", applier.apply)

---@param ctx ctx.Context
M.configure = ops.op("power.configure", function(ctx)
  return submit(plan.plan(ctx))
end)

return M
