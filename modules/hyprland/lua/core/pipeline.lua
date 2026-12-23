--- Pipeline: the stage between a system's plan and its apply.
---
--- A plan is a list of action records. Before anything reaches Hyprland it
--- passes through here, in this order:
---
---   1. log     the whole plan, at debug level (state over time, in the log)
---   2. skip    action kinds the debug file excludes (`skip=bind,focus`)
---   3. dedupe  state kinds identical to what was last applied (rules,
---              binds); events like `focus` are never deduped. A kind can
---              also be remembered for a limited time only (see `stateful`)
---   4. dryrun  if the debug file says so, stop here: log, apply nothing
---   5. apply   hand what is left to the system's apply function
---
--- "Last applied" is remembered per system and per kind, and only after an
--- apply succeeds. It goes stale if something outside this code changes the
--- same state, notably a config reload, so call M.invalidate() then.
---
--- Call run() from inside an operation (the system's `<name>.apply`), so the
--- debug file can target it by name, or inherit from an event above it.

local ops = require("core.ops")
local json = require("core.json")

local M = {}

-- system -> kind -> encoded group, as last applied
local last = {}

-- system -> kind -> when it was last applied (seconds), for kinds that expire
local last_at = {}

--- The clock, in seconds. A field so tests can move time.
M.clock = os.time

--- Forget what was last applied, for one system or for all.
---
---@param system? string
function M.invalidate(system)
  if system then
    last[system] = nil
    last_at[system] = nil
  else
    last = {}
    last_at = {}
  end
end

---@class pipeline.Result
---@field planned integer
---@field skipped integer    removed by the debug file
---@field unchanged integer  removed because identical to the last apply
---@field applied integer
---@field dryrun boolean

--- Run a plan through the stages.
---
---@param system string  name used to remember the last apply, e.g. "workspaces"
---@param actions { kind: string }[]
---@param apply fun(actions: table[])  applies what remains; may raise
---@param opts? { stateful?: table<string, boolean|number> }  kinds that are state, not events.
---   `true` remembers what was applied until invalidated; a number is how many
---   seconds the memory lasts, after which the same value is applied again (for
---   state that should be re-asserted now and then, like brightness).
---@return pipeline.Result
function M.run(system, actions, apply, opts)
  local stateful = opts and opts.stateful or {}
  local mods = ops.modifiers()

  ops.debug("plan", { system = system, actions = actions })

  local result = { planned = #actions, skipped = 0, unchanged = 0, applied = 0, dryrun = mods.dryrun }

  -- Group by kind to decide each kind as a whole.
  local counts, order = {}, {}
  local groups = {}
  for _, action in ipairs(actions) do
    if not counts[action.kind] then
      counts[action.kind] = 0
      groups[action.kind] = {}
      order[#order + 1] = action.kind
    end
    counts[action.kind] = counts[action.kind] + 1
    table.insert(groups[action.kind], action)
  end

  local keep, encoded = {}, {}
  local seen = last[system] or {}
  local seen_at = last_at[system] or {}
  local now = M.clock()

  for _, kind in ipairs(order) do
    if mods.skip[kind] then
      result.skipped = result.skipped + counts[kind]
    elseif stateful[kind] then
      encoded[kind] = json.encode(groups[kind])
      local max_age = stateful[kind]
      local fresh = type(max_age) ~= "number" or now - (seen_at[kind] or 0) < max_age
      if seen[kind] == encoded[kind] and fresh then
        result.unchanged = result.unchanged + counts[kind]
      else
        keep[kind] = true
      end
    else
      keep[kind] = true
    end
  end

  -- Keep the plan's own order across kinds.
  local remaining = {}
  for _, action in ipairs(actions) do
    if keep[action.kind] then
      remaining[#remaining + 1] = action
    end
  end

  if mods.dryrun then
    ops.debug("dry run: not applying", { system = system, would_apply = remaining })
    return result
  end

  if #remaining > 0 then
    apply(remaining)
    result.applied = #remaining

    -- Only kinds that were not skipped are in `encoded`, and unchanged ones
    -- already hold this value, so this records exactly what just applied.
    last[system] = last[system] or {}
    last_at[system] = last_at[system] or {}
    for kind, text in pairs(encoded) do
      last[system][kind] = text
      -- Only what was just sent starts a new window: an unchanged repeat must
      -- not extend it, or the value would never be re-asserted.
      if keep[kind] then
        last_at[system][kind] = now
      end
    end
  end

  ops.debug("applied", result)
  return result
end

--- The operation a system's plan goes through: `<system>.apply`. Named so
--- the debug file can target it (`display.apply dryrun`) and so everything
--- it logs carries that name.
---
---@param system string
---@param apply fun(actions: table[])
---@param opts? { stateful?: table<string, boolean|number> }
---@return fun(actions: table[]): pipeline.Result
function M.submitter(system, apply, opts)
  return ops.op(system .. ".apply", function(actions)
    return M.run(system, actions, apply, opts)
  end)
end

return M
