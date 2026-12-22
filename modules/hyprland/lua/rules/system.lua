--- Rules that apply to every window, or to a class of misbehaving ones.
---
--- Layer "global": evaluated last.

local c = require("rules.compose")
local rule = c.rule

return {
  -- Inhibit idle whenever any window is fullscreen.
  rule("Idle inhibit fullscreen", { class = "^(.*)$" }, { idle_inhibit = "fullscreen" }),

  -- Fix some dragging issues with XWayland
  rule("fix-xwayland-drags", {
    class = "^$",
    title = "^$",
    xwayland = true,
    float = true,
    fullscreen = false,
    pin = false,
  }, { no_focus = true }),
}
