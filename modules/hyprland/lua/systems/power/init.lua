--- The power system.
---
---   automation:   `automation.pause power` stops it until resumed (lib/automation)
---   debug file:   power.apply dryrun   # decide and log, change nothing

local ops = require("core.ops")
local pipeline = require("core.pipeline")
local plan = require("systems.power.plan")
local applier = require("systems.power.apply")
local automation = require("lib.automation")

local M = {}

-- The profile is set on every call, as it always was.
local submit = pipeline.submitter("power", applier.apply)

---@param ctx ctx.Context
M.configure = ops.op("power.configure", function(ctx)
  -- Paused by `aos hypr ipc call automation.pause`: change no profile.
  local paused, ends = automation.is_paused("power")
  if paused then
    ops.debug("paused: leaving the power profile alone", { ["until"] = ends })
    return
  end

  return submit(plan.plan(ctx))
end)

return M
