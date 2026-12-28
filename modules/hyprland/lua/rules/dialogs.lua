--- Dialogs and pickers: windows that open on top of something else.
---
--- Layer "dialogs": matched mostly by title, and the most specific thing
--- that can be said about a window, so these override app rules.
---
--- How to write a rule: README.md, beside this file.

local c = require("rules.compose")
local t, rule = c.traits, c.rule

return {
  rule(
    "Noctalia Settings",
    { initial_title = "Noctalia Settings" },
    t.panel,
    t.centered,
    c.opacity(0.95),
    c.size(0.75, 0.75)
  ),

  rule("Select what to share", { initial_title = "Select what to share" }, t.panel, t.centered, c.size(0.50, 0.50)),

  rule("SnapGene dialog", { class = "^SnapGene$", title = "^SnapGene$", modal = true }, t.centered, c.size(0.50, 0.50)),

  -- Fiji's GTK file chooser: centered, sized as a square at half the monitor
  -- height (monitor_w would overflow the height on wide monitors).
  rule(
    "Fiji file chooser",
    { class = "^(Java)$", initial_title = "^(Choose a file)$" },
    t.centered,
    { size = { "monitor_h * 0.60", "monitor_h * 0.60" } }
  ),

  rule("Thunar dialogs", { class = "^([Tt]hunar)$", title = "negative:(.*[Tt]hunar.*)" }, t.centered, t.float),

  rule("Authentication dialogs", { title = "^(Authentication Required)$" }, t.centered, t.float),

  rule(
    "Codium dialogs",
    { class = "(^codium|codium-url-handler|VSCodium)", title = "negative:(.*codium.*|.*VSCodium.*)" },
    t.float
  ),

  rule(
    "Heroic dialogs",
    { class = "^(com.heroicgameslauncher.hgl)$", title = "negative:(Heroic Games Launcher)" },
    t.float
  ),

  rule("Steam dialogs", { class = "^([Ss]team)$", title = "negative:^([Ss]team)$" }, t.float),

  rule("Workspace dialogs", { initial_title = "(Add Folder to Workspace|Open Files|wants to save)" }, t.float),

  rule("Workspace dialog sizing", { initial_title = "(Add Folder to Workspace|Open Files)" }, c.size(0.70, 0.60)),

  rule("Share picker", { initial_title = "(Select what to share)" }, t.pinned),
}
