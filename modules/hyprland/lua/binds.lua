local shared = require("shared")
local screenshot = require("lib.screenshot")[require("host").screenshot or "noctalia"]

-- Switching workspaces
--
-- The $mainMod+number focus binds are registered by
-- systems/workspaces (rules and binds planned from the current monitor setup):
-- with two or more monitors, keys 1-5 switch every monitor to its own block's
-- Nth workspace (N, N+5, N+10, ...), so all change together.
-- Moving a window (SUPER + SHIFT + key) is planned there too: plain keys up to
-- two monitors, a chord per monitor from three. Key 0 selects workspace 10.

hl.bind(shared.mainMod .. " + Return", hl.dsp.exec_cmd(shared.terminal))
local closeWindowBind = hl.bind(shared.mainMod .. " + Q", hl.dsp.window.close())
-- closeWindowBind:set_enabled(false)
hl.bind(shared.mainMod .. " + R", hl.dsp.exec_cmd("noctalia msg panel-toggle launcher"))
hl.bind(shared.mainMod .. " + E", hl.dsp.exec_cmd(shared.fileManager))
-- The monitor layout panel (noctalia-plugins/hypr-layout). M for monitors.
hl.bind(shared.mainMod .. " + M", hl.dsp.exec_cmd("noctalia msg panel-toggle alexos/hypr-layout:layout"))
hl.bind(shared.mainMod .. " + W", hl.dsp.exec_cmd("firefox-nightly"))
hl.bind(shared.mainMod .. " + ALT + Space", hl.dsp.window.float({ action = "toggle" }))
hl.bind(shared.mainMod .. " + SHIFT + S", hl.dsp.exec_cmd(screenshot.region))
hl.bind(shared.mainMod .. " + SHIFT + ALT + S", hl.dsp.exec_cmd(screenshot.edit))
hl.bind("CTRL + ALT + Delete", hl.dsp.exec_cmd("noctalia msg panel-open session"))
hl.bind(shared.mainMod .. " + F", hl.dsp.window.fullscreen({ action = "toggle" }))
hl.bind(shared.mainMod .. " + P", hl.dsp.window.pseudo())
hl.bind(shared.mainMod .. " + J", hl.dsp.layout("togglesplit")) -- dwindle only

-- Focus movement: SUPER + h/l (left/right only)
hl.bind(shared.mainMod .. " + h", hl.dsp.focus({ direction = "left" }), { repeating = true })
hl.bind(shared.mainMod .. " + l", hl.dsp.focus({ direction = "right" }), { repeating = true })

-- Resize columns: SUPER + SHIFT + h/l
hl.bind(shared.mainMod .. " + SHIFT + h", hl.dsp.layout("colresize -0.05"), { repeating = true })
hl.bind(shared.mainMod .. " + SHIFT + l", hl.dsp.layout("colresize +0.05"), { repeating = true })

-- Move/resize windows with shared.mainMod + LMB/RMB and dragging
hl.bind(shared.mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(shared.mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

--Special workspace
hl.bind("ALT + V", hl.dsp.workspace.toggle_special("apps"))
hl.bind("SUPER + SHIFT + T", hl.dsp.workspace.toggle_special("terminal"))

-- Laptop multimedia keys for volume and LCD brightness
hl.bind(
  "XF86AudioRaiseVolume",
  hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"),
  { locked = true, repeating = true }
)
hl.bind(
  "XF86AudioLowerVolume",
  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
  { locked = true, repeating = true }
)
hl.bind(
  "XF86AudioMute",
  hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
  { locked = true, repeating = true }
)
hl.bind(
  "XF86AudioMicMute",
  hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),
  { locked = true, repeating = true }
)
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("noctalia msg brightness-up 10"), { locked = true, repeating = true })
hl.bind(
  "XF86MonBrightnessDown",
  hl.dsp.exec_cmd("noctalia msg brightness-down 10"),
  { locked = true, repeating = true }
)

-- Requires playerctl
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })
