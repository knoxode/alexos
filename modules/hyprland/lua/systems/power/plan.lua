--- Power: which power profile fits the power source. Pure function.
---
--- Actions:
---   { kind = "powerprofile", profile = "performance" | "power-saver" }

local M = {}

---@param ctx ctx.Context
---@return { kind: string, profile: string }[]
function M.plan(ctx)
  return { { kind = "powerprofile", profile = ctx.on_AC and "performance" or "power-saver" } }
end

return M
