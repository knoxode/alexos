-- Tests for rules/compose.lua and rules/layers.lua. Run from the repo root:
--   lua modules/hyprland/tests/rules_test.lua

package.path = "modules/hyprland/lua/?.lua;modules/hyprland/lua/?/init.lua;" .. package.path

local c = require("rules.compose")
local layers_mod = require("rules.layers")

local passed, failed = 0, 0

local function eq(actual, expected, what)
  if actual ~= expected then
    error(string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
  end
end

local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL " .. name .. "\n     " .. tostring(err))
  end
end

-- compose --------------------------------------------------------------------------

test("compose: a rule is its name and match plus every piece, merged left to right", function()
  local r = c.rule("X", { class = "x" }, c.traits.float, c.traits.centered, c.size(0.5, 0.25))
  eq(r.name, "X")
  eq(r.match.class, "x")
  eq(r.float, true)
  eq(r.center, true)
  eq(r.size[1], "monitor_w * 0.50")
  eq(r.size[2], "monitor_h * 0.25")
end)

test("compose: later pieces win on a clash", function()
  eq(c.rule("X", {}, c.opacity("0.5"), c.opacity("0.9")).opacity, "0.9")
  eq(c.rule("X", {}, c.traits.opaque, c.opacity("0.5")).opacity, "0.5")
end)

test("compose: traits are not changed by building rules from them", function()
  local before = c.traits.panel.opacity
  local r = c.rule("X", {}, c.traits.panel, c.opacity("0.1"))
  eq(r.opacity, "0.1")
  eq(c.traits.panel.opacity, before, "the shared trait")
end)

test("compose: panel is float, translucent, no blur, focus on activate; centered is separate", function()
  local p = c.traits.panel
  eq(p.float, true)
  eq(p.opacity, 0.8)
  eq(p.no_blur, true)
  eq(p.focus_on_activate, true)
  eq(p.center, nil, "centering is its own trait")
end)

-- layers -----------------------------------------------------------------------------

local function names(list)
  local out = {}
  for _, r in ipairs(list) do
    out[#out + 1] = r.name
  end
  return out
end

test("layers: the order is tags, tag effects, apps, dialogs, global", function()
  local order = {}
  for _, layer in ipairs(layers_mod.layers) do
    order[#order + 1] = layer.name
  end
  eq(table.concat(order, ","), "tags,tag effects,apps,dialogs,global")
end)

test("layers: the real rules are consistent (unique names, every tag set before use)", function()
  local problems = layers_mod.validate(layers_mod.layers)
  eq(#problems, 0, "problems: " .. table.concat(problems, "; "))
end)

test("layers: every rule has a name and a match", function()
  for _, layer in ipairs(layers_mod.layers) do
    for _, rule in ipairs(layer.rules) do
      assert(type(rule.name) == "string" and rule.name ~= "", "unnamed rule in " .. layer.name)
      assert(type(rule.match) == "table", rule.name .. " has no match")
    end
  end
end)

test("layers: a duplicate name is reported", function()
  local problems = layers_mod.validate({
    { name = "a", rules = { { name = "same", match = {} } } },
    { name = "b", rules = { { name = "same", match = {} } } },
  })
  eq(#problems, 1)
  assert(problems[1]:find("duplicate"), problems[1])
end)

test("layers: matching a tag before it is set is reported; after it is fine", function()
  local bad = layers_mod.validate({
    { name = "effects", rules = { { name = "uses", match = { tag = "x" } } } },
    { name = "tags", rules = { { name = "sets", match = {}, tag = "+x" } } },
  })
  eq(#bad, 1)
  assert(bad[1]:find("before any rule sets it"), bad[1])

  local good = layers_mod.validate({
    { name = "tags", rules = { { name = "sets", match = {}, tag = "+x" } } },
    { name = "effects", rules = { { name = "uses", match = { tag = "x" } } } },
  })
  eq(#good, 0)
end)

test("layers: register emits in layer order and refuses an inconsistent set", function()
  local emitted = {}
  local host = {
    window_rule = function(rule)
      emitted[#emitted + 1] = rule.name
    end,
  }
  layers_mod.register({
    { name = "one", rules = { { name = "a", match = {} }, { name = "b", match = {} } } },
    { name = "two", rules = { { name = "c", match = {} } } },
  }, host)
  eq(table.concat(emitted, ","), "a,b,c")

  emitted = {}
  local ok, err = pcall(layers_mod.register, {
    { name = "one", rules = { { name = "a", match = { tag = "never-set" } } } },
  }, host)
  eq(ok, false)
  assert(tostring(err):find("inconsistent"), tostring(err))
  eq(#emitted, 0, "nothing emitted from an inconsistent set")
end)

test("layers: the real rules register in tags -> effects -> apps -> dialogs -> global order", function()
  local emitted = {}
  layers_mod.register(layers_mod.layers, {
    window_rule = function(rule)
      emitted[#emitted + 1] = rule.name
    end,
  })
  local index = {}
  for i, name in ipairs(emitted) do
    index[name] = i
  end
  assert(index["Browser tag"] < index["Browser opacity"], "tag before its effect")
  assert(index["Browser opacity"] < index["Inkscape"], "effects before apps")
  assert(index["Ferdium"] < index["Select what to share"], "apps before dialogs")
  assert(index["Share picker"] < index["Idle inhibit fullscreen"], "dialogs before global")
  eq(#emitted, 45)
end)

test("rules: each tag is used by exactly the rules that say so (no tag effect without its tag)", function()
  local set = {}
  for _, rule in ipairs(layers_mod.layers[1].rules) do
    set[rule.tag:sub(2)] = true
  end
  for _, rule in ipairs(layers_mod.layers[2].rules) do
    assert(set[rule.match.tag], rule.name .. " applies to a tag nothing sets")
  end
end)

-- types.lua is what the editor suggests, so a field used here must be in it.
test("types: every field the rules use is listed for completion", function()
  local file = assert(io.open("modules/hyprland/lua/rules/types.lua"))
  local listed, class = {}, nil
  for line in file:lines() do
    class = line:match("^%-%-%-@class (%S+)") or class
    local field = line:match("^%-%-%-@field ([%w_]+)%?")
    if field then
      listed[class] = listed[class] or {}
      listed[class][field] = true
    end
  end
  file:close()

  for _, layer in ipairs(layers_mod.layers) do
    for _, rule in ipairs(layer.rules) do
      for key in pairs(rule.match) do
        assert(listed["rules.Match"][key], rule.name .. " matches on " .. key .. ", which is not in rules.Match")
      end
      for key in pairs(rule) do
        if key ~= "name" and key ~= "match" then
          assert(listed["rules.Piece"][key], rule.name .. " sets " .. key .. ", which is not in rules.Piece")
        end
      end
    end
  end
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
