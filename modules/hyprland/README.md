# Hyprland Lua configuration

The architecture, host policy, diagnostics, window rules, testing and the
live-editing workflow are in
[`docs/architecture/hyprland.md`](../../docs/architecture/hyprland.md).

The Lua is in [`lua/`](lua/); [`default.nix`](default.nix) places it into
`/etc/xdg/hypr/`, where Hyprland finds it for every user. Host data (policy,
autostart, keyboards) is generated from `modules/hosts/<host>/default.nix` (`alexos.hyprland`). Run the
tests with `bash modules/hyprland/tests/run.sh`.

The commands are `aos hypr logs|debug|explain` (and `dev`); see the Diagnostics
section of the architecture doc. Their tests: `bash modules/hyprland/tests/tools_test.sh`.
