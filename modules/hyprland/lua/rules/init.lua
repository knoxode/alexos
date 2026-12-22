--- Window rules: register every layer with Hyprland.
---
--- The layers, their order and the checks on them are in rules/layers.lua.

require("rules.layers").register(require("rules.layers").layers)
