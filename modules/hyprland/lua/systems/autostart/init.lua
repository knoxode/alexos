--- The autostart system.
---
---   debug file:   autostart.apply debug    # see what is launched
---                 autostart.apply dryrun   # log the launches, start nothing

local ops = require("core.ops")
local pipeline = require("core.pipeline")
local plan = require("systems.autostart.plan")
local applier = require("systems.autostart.apply")

local M = {}

-- Launches happen once per session start; nothing is deduplicated.
local submit = pipeline.submitter("autostart", applier.apply)

M.session = ops.op("autostart.session", function()
  return submit(plan.session())
end)

---@param ctx ctx.Context
M.apps = ops.op("autostart.apps", function(ctx)
  return submit(plan.apps(ctx))
end)

M.shutdown = ops.op("autostart.shutdown", function()
  applier.shutdown()
end)

return M
