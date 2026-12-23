# Noctalia Keybindings

**Source**: `modules/desktop/noctalia/settings.nix` (keybinds section)

---

## Global Navigation

| Key | Action |
|-----|--------|
| `Escape` | Cancel |
| `Up` / `Down` / `Left` / `Right` | Navigate |
| `Return` / `KP_Enter` | Validate/Select |

---

## Session Shortcuts (lockscreen / session menu)

| Key | Action |
|-----|--------|
| `1` | Lock |
| `2` | Logout |
| `3` | Lock and suspend |
| `4` | Reboot |
| `5` | Shutdown (destructive) |

---

## Control Center Shortcuts

| Shortcut | Type |
|----------|------|
| WiFi | Network |
| Bluetooth | Device |
| Caffeine | Keep awake |
| Nightlight | Display |
| Notification | DND |
| Power Profile | Performance |

---

## OSD (On-Screen Display) Triggers

| Trigger | Display |
|---------|---------|
| Volume keys | Volume OSD |
| Brightness keys | Brightness OSD |
| Keyboard layout switch | Layout OSD |
| Caps/Num/Scroll lock | Lock keys OSD |
| Media keys | Media OSD |
| Nightlight toggle | Nightlight OSD |
| Power profile change | Power profile OSD |
| Bluetooth toggle | Bluetooth OSD |
| DND toggle | DND OSD |

---

## Screenshot

| Key | Action |
|-----|--------|
| `SUPER + SHIFT + S` | Region screenshot, copied to the clipboard (via Hyprland) |
| `SUPER + SHIFT + ALT + S` | The same, to draw on first (via Hyprland) |

---

## Panel Interaction

| Action | Trigger |
|--------|---------|
| Launcher | `SUPER + R` (via Hyprland) |
| Session menu | `CTRL + ALT + Delete` (via Hyprland) |
| Control center | Click panel end widgets |

---

## Verification

```bash
# The config is built into the package
noctalia config export
# Or check via noctalia settings (SUPER+Z)
```