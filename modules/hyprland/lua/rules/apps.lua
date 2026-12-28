--- Per-application window rules.
---
--- Layer "apps": more specific than a tag group's look, so these override
--- tag effects. Dialogs and pickers (rules/dialogs.lua) override these.
---
--- How to write a rule: README.md, beside this file.

local c = require("rules.compose")
local t, rule = c.traits, c.rule

return {
  -- Template / Xwayland tweak
  rule("Resolve blur fix", { class = "^(\\bresolve\\b)$", xwayland = true }, t.no_blur),

  rule("Winboat", { class = "^winboat.*$", xwayland = true }, {
    suppress_event = "fullscreen maximize activatefocus",
    no_initial_focus = true,
    no_anim = true,
    no_shadow = true,
    no_blur = true,
    xray = false,
    opaque = true,
    no_dim = true,
    force_rgbx = true,
  }),

  rule(
    "Qalculate",
    { class = "io.github.Qalculate.qalculate-qt" },
    t.panel,
    t.pinned,
    c.size(0.25, 0.90),
    { move = { "monitor_w - (monitor_w * 0.25) - 11", "monitor_h * 0.05" } }
  ),

  rule("Chat float", { class = "^(discord-canary|obsidian|Spotify|Texts)$" }, {
    no_initial_focus = true,
    suppress_event = "fullscreen maximize activatefocus fullscreenoutput",
    -- Keep the special workspace hidden even when an app forks and the
    -- exec-time rule cannot follow it.
    workspace = "special:apps silent",
    opacity = "0.7 override 0.7 override 0.7 override",
  }),

  rule(
    "Kitty dropterm",
    { class = "^(com.mitchellh.ghostty)$", workspace = "special:terminal" },
    t.float,
    t.centered,
    t.no_blur,
    c.size(0.90, 0.40),
    {
      border_size = 0,
      suppress_event = "fullscreen maximize",
      opacity = "0.98 override 0.98 override",
    }
  ),

  -- Fiji is multi-window (main window plus each image window); float all of
  -- them. The file chooser is a separate XWayland client with class "Java".
  rule("Fiji float", { class = "^(fiji-Main|Java)$" }, t.float),

  rule("youtube-idle-inhibit", { class = "firefox.*", title = ".*YouTube.*" }, {
    border_color = {
      colors = {
        "rgb(A020F0)", -- Purple
        "rgb(DC143C)", -- Crimson
        "rgb(FF3535)", -- Bright red
      },
      angle = 45,
    },
    idle_inhibit = "focus",
  }),

  rule("whatsapp-border", { class = "firefox.*", title = ".*WhatsApp.*" }, {
    border_color = {
      colors = {
        "rgb(25D366)", -- WhatsApp green
        "rgb(00C9A7)", -- Teal
        "rgb(00FF88)", -- Neon green
        "rgb(25D366)", -- Back to green
      },
      angle = 45,
    },
  }),

  rule("Waypaper float", { class = "^([Ww]aypaper)$" }, t.float),

  rule("Video player no opacity", { class = "^(org.jellyfin.JellyfinDesktop|tv.plex.Plex)$" }, t.float, t.opaque),

  rule("Inkscape", { class = "org.inkscape.Inkscape" }, t.opaque),

  rule("Ferdium", { class = "^([Ff]erdium)$" }, t.float, c.size(0.60, 0.70)),

  rule("PiP", { title = "^(Picture-in-Picture)$" }, t.float, t.pinned, {
    keep_aspect_ratio = true,
    move = "72% 7%",
  }, c.opacity("0.95 0.75")),

  rule("Media float", { class = "^(mpv|com.github.rafostar.Clapper)$" }, t.float),

  rule("Editor opacity", { class = "^(gedit|org.gnome.TextEditor|mousepad)$" }, c.opacity("0.8 0.7")),

  rule("Seahorse opacity", { class = "^(seahorse)$" }, c.opacity("0.9 0.8")),
}
