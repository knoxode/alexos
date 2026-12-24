--- The commands behind the screenshot keys, by tool. A host picks the tool with
--- alexos.hyprland.screenshot, which also installs what it calls.
---
---   region  select an area and copy it
---   edit    select an area and draw on it before copying or saving
return {
  noctalia = {
    region = "noctalia msg screenshot-region",
    edit = "noctalia msg screenshot-region --annotate",
  },
  grim = {
    region = 'grim -g "$(slurp -d)" - | wl-copy',
    edit = 'grim -g "$(slurp)" - | swappy -f -',
  },
}
