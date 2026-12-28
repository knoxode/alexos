# Writing a window rule

```lua
rule("Calculator", { class = "^(org.gnome.Calculator)$" }, t.float, c.size(0.25, 0.50), { border_size = 0 })
```

A rule has a name, the windows it is for, then as many pieces as you like. When two
pieces set the same thing, the later one wins.

Neovim suggests what fits as you type, and `K` explains what is under the cursor:

| Type | To get |
|------|--------|
| `t.` | Ready-made traits: `float`, `centered`, `opaque`, `panel` and so on |
| `c.` | `c.size(width, height)` and `c.opacity(value)` |
| a field name in the first `{ }` | What a window can be matched on |
| a field name in a later `{ }` | Everything Hyprland can do to it |

A trait that does not exist, or a value of the wrong kind, is underlined.

## Where a rule goes

| File | For |
|------|-----|
| `apps.lua` | One app |
| `dialogs.lua` | Dialogs and pickers |
| `tags.lua` | A group of apps that should look the same |
| `system.lua` | Every window |

## Common changes

**Find the class and title of a window:** `hyprctl clients`

**Opacity:**

```lua
c.opacity("0.9 0.7") -- focused, not focused
c.opacity("0.6 override 0.6 override") -- exactly 0.6, ignoring the global opacity
```

**Anything without a trait or helper** goes in a table, and works the same way:

```lua
{ no_shadow = true, rounding = 0 }
```

**A new trait:** add it to `M.traits` in `compose.lua` with a comment above it. The
name and the comment then show up after `t.`:

```lua
--- See-through, with no blur.
glass = { opacity = "0.6 override 0.6 override", no_blur = true },
```

## See it live

`aos hypr dev relink on` runs the config from your checkout, and saving a file
reloads it. Open the window again if its size or position did not change: those are
set only when it opens. `hyprctl configerrors` lists mistakes.
