--- Composing window rules from small named pieces.
---
--- A rule is a name, a match and any number of pieces merged left to right
--- (later pieces win on a clash):
---
---   rule("Qalculate", { class = "io.github.Qalculate.qalculate-qt" },
---     t.panel, t.pinned, size(0.25, 0.90), { move = { ... } })
---
--- A piece is either a trait (a named bundle of properties, below) or a
--- plain table of properties. Traits describe what a window should look like
--- or how a known problem is worked around, so an app is a short list of
--- those, not a copy of their properties.

local M = {}

--- Opacity that overrides every other opacity rule (active, inactive,
--- fullscreen): the window is never made transparent.
local OPAQUE = "1.0 override 1.0 override 1.0 override"

---@alias rules.Piece table<string, any>

--- Named bundles of properties.
---@type table<string, rules.Piece>
M.traits = {
  float = { float = true },
  centered = { center = true },
  pinned = { pin = true },
  no_blur = { no_blur = true },
  fullscreen = { fullscreen = true },
  opaque = { opacity = OPAQUE },

  --- A floating, slightly transparent window with no blur: the look of
  --- settings windows and small utilities. Add `centered` to center it.
  panel = {
    float = true,
    opacity = 0.8,
    no_blur = true,
    focus_on_activate = true,
  },
}

--- A window size as fractions of the monitor.
---
---   size(0.5, 0.5)  -->  { size = { "monitor_w * 0.50", "monitor_h * 0.50" } }
---
---@param width number
---@param height number
---@return rules.Piece
function M.size(width, height)
  return {
    size = {
      string.format("monitor_w * %.2f", width),
      string.format("monitor_h * %.2f", height),
    },
  }
end

---@param value string|number
---@return rules.Piece
function M.opacity(value)
  return { opacity = value }
end

--- Build a rule from a name, a match and pieces.
---
---@param name string
---@param match table
---@param ... rules.Piece
---@return table
function M.rule(name, match, ...)
  local built = { name = name, match = match }

  for _, piece in ipairs({ ... }) do
    for key, value in pairs(piece) do
      built[key] = value
    end
  end

  return built
end

return M
