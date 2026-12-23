--- Window rule layers: which rules exist, in what order, and the checks on
--- that order. Pure: nothing here talks to Hyprland until register() is called.
---
--- Hyprland evaluates rules in order and a later rule overrides an earlier
--- one on the same property, so the order of the layers below is the
--- precedence: general first, specific last.
---
---   1. tags         give windows their group tags
---   2. tag effects  what each group looks like by default
---   3. apps         one app's own quirks, overriding its group's look
---   4. dialogs      dialogs and pickers, overriding the app they belong to
---   5. global       rules that apply to every window
---
--- The order is checked when the config loads: a rule that matches on a tag
--- must come after the rule that sets it, and names must be unique, because
--- they are how a rule is found in `hyprctl` and in the logs.

local tags = require("rules.tags")

local M = {}

---@class rules.Layer
---@field name string
---@field rules table[]

---@type rules.Layer[]
M.layers = {
  { name = "tags", rules = tags.set },
  { name = "tag effects", rules = tags.effects },
  { name = "apps", rules = require("rules.apps") },
  { name = "dialogs", rules = require("rules.dialogs") },
  { name = "global", rules = require("rules.system") },
}

--- Check a list of layers. Returns a problem per mistake; empty when fine.
---
---@param layers rules.Layer[]
---@return string[] problems
function M.validate(layers)
  local problems = {}
  local seen_names = {}
  local tags_set = {}

  for _, layer in ipairs(layers) do
    for _, rule in ipairs(layer.rules) do
      if seen_names[rule.name] then
        problems[#problems + 1] = string.format("duplicate rule name %q (layers %s and %s)", rule.name, seen_names[rule.name], layer.name)
      end
      seen_names[rule.name] = layer.name

      local wanted = rule.match and rule.match.tag
      if wanted and not tags_set[wanted] then
        problems[#problems + 1] = string.format("rule %q matches tag %q before any rule sets it (layer %s)", rule.name, wanted, layer.name)
      end

      if type(rule.tag) == "string" and rule.tag:sub(1, 1) == "+" then
        tags_set[rule.tag:sub(2)] = true
      end
    end
  end

  return problems
end

--- Register the rules with Hyprland, layer by layer.
---
---@param layers rules.Layer[]
---@param host? table  the Hyprland API, defaults to the global `hl`
function M.register(layers, host)
  host = host or hl

  local problems = M.validate(layers)
  if #problems > 0 then
    error("window rules are inconsistent:\n  " .. table.concat(problems, "\n  "), 0)
  end

  for _, layer in ipairs(layers) do
    for _, rule in ipairs(layer.rules) do
      host.window_rule(rule)
    end
  end
end


return M
