--- The brightness system.
---
---   automation:   `automation.pause brightness` stops it until resumed (lib/automation)
---   debug file:   brightness.update debug   # see the inputs and the result
---                 brightness.apply dryrun   # calculate and log, set nothing

local ops = require("core.ops")
local pipeline = require("core.pipeline")
local plan = require("systems.brightness.plan")
local applier = require("systems.brightness.apply")
local sun = require("lib.sun")
local automation = require("lib.automation")

local M = {}

-- The brightness command is not read back (it may be a tool outside Hyprland),
-- so the pipeline remembers what was last sent. The same value, with the same
-- command, within this many seconds counts as unchanged and is not re-sent: it
-- drops the repeats one power event causes. After that it is sent again, so
-- the periodic refresh still corrects a brightness changed by hand.
local RESEND_AFTER = 60

local submit = pipeline.submitter("brightness", applier.apply, { stateful = { brightness = RESEND_AFTER } })

---@param ctx ctx.Context
M.update = ops.op("brightness.update", function(ctx)
  -- Paused by `aos hypr ipc call automation.pause`: set nothing, leave what is.
  local paused, ends = automation.is_paused("brightness")
  if paused then
    ops.debug("paused: leaving the brightness alone", { ["until"] = ends })
    return
  end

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
