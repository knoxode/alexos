--- Appearance: effects that cost battery. Pure function.
---
--- Blur and shadows are on while on AC and off on battery.
---
--- Actions:
---   { kind = "decoration", profile = "ac" | "battery" }

local M = {}

---@param ctx ctx.Context
---@return { kind: string, profile: string }[]
function M.plan(ctx)
  return { { kind = "decoration", profile = ctx.on_AC and "ac" or "battery" } }
end

return M
