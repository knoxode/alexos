--- Appearance: effects that cost battery. Pure function.
---
--- Laptops never blur, and drop shadows too while on battery. Desktops keep both.
---
--- Actions:
---   { kind = "decoration", profile = "desktop" | "laptop" | "battery" }

local M = {}

---@param ctx ctx.Context
---@return { kind: string, profile: string }[]
function M.plan(ctx)
  local profile = "desktop"
  if ctx.has_battery then
    profile = ctx.on_AC and "laptop" or "battery"
  end
  return { { kind = "decoration", profile = profile } }
end

return M
