--- Composing window rules from small named pieces.
---
--- A rule is a name, a match and any number of pieces merged left to right
--- (later pieces win on a clash):
---
---   rule("Qalculate", { class = "io.github.Qalculate.qalculate-qt" },
---     t.panel, t.pinned, c.size(0.25, 0.90), { move = { ... } })
---
--- A piece is a trait (a named one, below), c.size, c.opacity, or a plain table
--- of effects. README.md here shows how to write each; types.lua lists every
--- match field and effect.

local M = {}

--- Ready-made pieces, used as `t.<name>`. To add one, give it a name and a
--- comment here: both then show up when you type `t.` in a rules file.
---@class rules.Traits
M.traits = {
  --- Float the window.
  float = { float = true },

  --- Center the window. For floating windows.
  centered = { center = true },

  --- Show the window on every workspace. For floating windows.
  pinned = { pin = true },

  --- No blur behind the window.
  no_blur = { no_blur = true },

  --- Open fullscreen.
  fullscreen = { fullscreen = true },

  --- Never transparent, whatever other opacity rules say.
  opaque = { opacity = "1.0 override 1.0 override 1.0 override" },

  --- The look of settings windows and small utilities: floating, 0.8 opacity,
  --- no blur, focused when the app asks. Add `t.centered` to center it.
  panel = {
    float = true,
    opacity = 0.8,
    no_blur = true,
    focus_on_activate = true,
  },
}

--- Window size as a share of the monitor, for floating windows.
---
--- ```lua
--- c.size(0.90, 0.40) -- 90% of its width, 40% of its height
--- ```
---
---@param width number  0 to 1
---@param height number  0 to 1
---@return rules.Piece
function M.size(width, height)
  return {
    size = {
      string.format("monitor_w * %.2f", width),
      string.format("monitor_h * %.2f", height),
    },
  }
end

--- Window opacity: 0 is invisible, 1 is solid.
---
--- ```lua
--- c.opacity(0.8) -- always
--- c.opacity("0.9 0.7") -- focused, not focused
--- c.opacity("0.9 0.7 1.0") -- focused, not focused, fullscreen
--- c.opacity("0.6 override 0.6 override") -- exactly 0.6
--- ```
---
--- The value is multiplied by the global opacity settings. `override` after a
--- number uses that number as it is.
---
---@param value string|number
---@return rules.Piece
function M.opacity(value)
  return { opacity = value }
end

--- Build a rule: a name, which windows it is for, then any number of pieces.
--- When two pieces set the same thing, the later one wins.
---
--- ```lua
--- rule("Calculator", { class = "^(org.gnome.Calculator)$" },
---   t.float, t.centered, c.size(0.25, 0.50), { border_size = 0 })
--- ```
---
---@param name string  Unique among all rules
---@param match rules.Match  See `hyprctl clients` for the values
---@param ... rules.Piece  `t.<trait>`, `c.size()`, `c.opacity()` or a table of effects
---@return HL.WindowRuleSpec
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
