--- The workspaces system: plan, pipeline, apply, as filterable operations.
---
--- Events call layout / repair / restore with a ctx. Each plans (pure),
--- then submits the plan to workspaces.apply, which runs it through the
--- pipeline (log, skip, dedupe, dry run) and applies what is left.
---
---   debug file:   workspaces.plan debug       # see what is planned
---                 workspaces.apply dryrun     # plan and log, change nothing
---                 workspaces.apply skip=bind  # leave the keys alone

local ops = require("core.ops")
local pipeline = require("core.pipeline")
local plan = require("systems.workspaces.plan")
local applier = require("systems.workspaces.apply")

local M = {}

-- Rules and binds are state (re-applying identical ones is wasted work);
-- focus changes are events, so they always run.
local STATEFUL = { rule = true, bind = true }

--- The workspace that was active while a single monitor was connected, so
--- it can be restored after an external monitor is unplugged.
local remembered = nil

local plan_layout = ops.op("workspaces.plan.layout", plan.layout)
local plan_repair = ops.op("workspaces.plan.repair", plan.repair)

local submit = ops.op("workspaces.apply", function(actions)
  return pipeline.run("workspaces", actions, applier.apply, { stateful = STATEFUL })
end)

---@param ctx ctx.Context
M.layout = ops.op("workspaces.layout", function(ctx)
  return submit(plan_layout(ctx))
end)

--- Move a monitor that came up on an out-of-range empty workspace back to
--- its own range. Pass a ctx read after the layout's rules took effect.
---
---@param ctx ctx.Context
M.repair = ops.op("workspaces.repair", function(ctx)
  return submit(plan_repair(ctx))
end)

---@param ctx ctx.Context
M.restore = ops.op("workspaces.restore", function(ctx)
  return submit(plan.restore(ctx, remembered))
end)

--- Remember the active workspace while exactly one monitor is connected.
---
---@param ctx ctx.Context
---@param workspace_name string|nil
M.remember = ops.op("workspaces.remember", function(ctx, workspace_name)
  if #ctx.monitors == 1 and workspace_name then
    remembered = workspace_name
    ops.debug("remembered", { workspace = workspace_name })
  end
end)

--- Forget everything the pipeline thinks is applied. Call on config reload.
function M.invalidate()
  pipeline.invalidate("workspaces")
end

return M
