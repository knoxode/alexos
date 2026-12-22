--- The brightness system.
---
---   debug file:   brightness.update debug   # see the inputs and the result
---                 brightness.apply dryrun   # calculate and log, set nothing

local ops = require("core.ops")
local pipeline = require("core.pipeline")
local plan = require("systems.brightness.plan")
local applier = require("systems.brightness.apply")
local sun = require("lib.sun")

local M = {}

-- Brightness is set on every call, as it always was (a periodic refresh is
-- meant to re-apply it), so nothing is deduplicated here.
local submit = pipeline.submitter("brightness", applier.apply)

---@param ctx ctx.Context
M.update = ops.op("brightness.update", function(ctx)
  local now = os.time()
  local start_time, end_time = sun.effective(sun.times(now), now)
  local actions = plan.plan(ctx, now, start_time, end_time)

  ops.debug("brightness", {
    percent = actions[1].percent,
    on_AC = ctx.on_AC,
    window_start = start_time,
    window_end = end_time,
  })

  return submit(actions)
end)

return M
