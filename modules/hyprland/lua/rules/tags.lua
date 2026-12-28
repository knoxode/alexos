--- Tags: group windows, then say what the group looks like.
---
--- Each entry holds both halves together. `set` lists the rules that give
--- the tag to a window; `apply` (optional) is what the tag then does to
--- every window carrying it. Adding an app to a group is one edit here.
---
--- The two halves go into different layers (see rules/init.lua): every tag
--- is set first, then the group effects come, then app rules and dialogs
--- override them where they are more specific.
---
--- How to write a rule: README.md, beside this file.

local c = require("rules.compose")
local t, rule = c.traits, c.rule

---@class rules.TagEntry
---@field tag string
---@field set { name: string, match: rules.Match }[]
---@field apply? { [1]: string, [integer]: rules.Piece }  rule name, then pieces

---@type rules.TagEntry[]
local TAGS = {
  {
    tag = "file-manager",
    set = {
      {
        name = "File manager tag",
        match = { class = "^([Tt]hunar|org.gnome.Nautilus|[Pp]cmanfm-qt)$" },
      },
    },
    apply = { "File manager opacity", c.opacity("0.9 0.8") },
  },

  {
    tag = "terminal",
    set = {
      {
        name = "Terminal tag",
        match = { class = "^(com.mitchellh.ghostty|org.wezfurlong.wezterm|Alacritty|kitty|kitty-dropterm)$" },
      },
    },
    -- No group effect for now. To make terminals translucent:
    -- apply = { "Terminal opacity", c.opacity("0.8 override 0.7 override 0.8 override") },
  },

  {
    tag = "browser",
    set = {
      {
        name = "Browser tag",
        match = {
          class = "^(Brave-browser(-beta|-dev|-unstable)?|[Ff]irefox-nightly|[Ff]irefox|org.mozilla.firefox|[Ff]irefox-esr|[Gg]oogle-chrome(-beta|-dev|-unstable)?|[Tt]horium-browser|[Cc]achy-browser)$",
        },
      },
    },
    apply = { "Browser opacity", t.opaque },
  },

  {
    tag = "projects",
    set = {
      {
        name = "Projects tag",
        match = { class = "^(codium|codium-url-handler|VSCodium|VSCode|code-url-handler)$" },
      },
    },
    apply = { "Projects opacity", c.opacity("0.9 0.8") },
  },

  {
    tag = "im",
    set = {
      {
        name = "IM tag",
        match = {
          class = "^([Dd]iscord|[Ww]ebCord|[Vv]esktop|[Ff]erdium|[Ww]hatsapp-for-linux|org.telegram.desktop|io.github.tdesktop_x64.TDesktop|teams-for-linux)$",
        },
      },
    },
    apply = { "IM opacity", c.opacity("0.94 0.86") },
  },

  {
    tag = "games",
    set = {
      {
        name = "Games tag",
        match = { class = "^(gamescope|steam_app_\\d+)$" },
      },
    },
    apply = { "Games fullscreen", t.no_blur, t.fullscreen },
  },

  {
    tag = "gamestore",
    set = {
      {
        name = "Gamestore tag",
        match = { class = "^([Ss]team|com.heroicgameslauncher.hgl)$" },
      },
      {
        name = "Lutris gamestore tag",
        match = { title = "^([Ll]utris)$" },
      },
    },
  },

  {
    tag = "settings",
    set = {
      {
        name = "Settings tag",
        match = {
          class = "^(gnome-disks|wihotspot(-gui)?|[Rr]ofi|file-roller|org.gnome.FileRoller|nm-applet|nm-connection-editor|blueman-manager|pavucontrol|org.pulseaudio.pavucontrol|com.saivert.pwvucontrol|nwg-look|qt5ct|qt6ct|[Yy]ad|xdg-desktop-portal-gtk|.blueman-manager-wrapped|nwg-displays)$",
        },
      },
    },
    apply = { "Settings float", t.float, t.centered, c.size(0.70, 0.70), c.opacity("0.8 0.7") },
  },
}

local set_rules, effect_rules = {}, {}

for _, entry in ipairs(TAGS) do
  for _, tagging in ipairs(entry.set) do
    set_rules[#set_rules + 1] = rule(tagging.name, tagging.match, { tag = "+" .. entry.tag })
  end

  if entry.apply then
    local name = entry.apply[1] --[[@as string]]
    effect_rules[#effect_rules + 1] =
      rule(name, { tag = entry.tag }, table.unpack(entry.apply, 2) --[[@as rules.Piece]])
  end
end

return { set = set_rules, effects = effect_rules }
