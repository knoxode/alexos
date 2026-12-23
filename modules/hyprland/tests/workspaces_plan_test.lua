-- Tests for ctx.lua and systems/workspaces/plan.lua. Run from the repo root:
--   lua modules/hyprland/tests/workspaces_plan_test.lua
--
-- The main test is differential: the same monitor setups go through the old
-- helpers/workspaces.lua (against a recording stub of Hyprland) and through
-- the new pure plan, and the resulting rules, binds and repairs must match.

package.path = "modules/hyprland/lua/?.lua;" .. package.path

-- The old implementation, kept only as a reference: it lives in the hypr-lua
-- worktree (modules/home/hyprland). Without it the differential test is skipped.
local OLD_ROOT = os.getenv("HOME") .. "/alexos/.worktrees/hypr-lua/modules/home/hyprland"
local OLD_AVAILABLE = io.open(OLD_ROOT .. "/helpers/workspaces.lua", "r") ~= nil
local NEW_PATH = package.path

local ctx_mod = require("ctx")
local plan = require("systems.workspaces.plan")

local passed, failed = 0, 0

local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL " .. name .. "\n     " .. tostring(err))
  end
end

local function eq(actual, expected, what)
  if actual ~= expected then
    error(string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
  end
end

--- Compact text form of a list of actions, to compare and to print.
local function show(actions)
  local out = {}
  for _, a in ipairs(actions) do
    if a.kind == "rule" then
      out[#out + 1] = string.format("rule %s@%s%s", a.workspace, a.monitor, a.default and "*" or "")
    elseif a.kind == "bind" and a.mode == "switch" then
      out[#out + 1] = string.format("switch %d->%s", a.key, table.concat(a.workspaces, "/"))
    elseif a.kind == "bind" and a.mode == "move" then
      out[#out + 1] = string.format("move %d->%s", a.key, tostring(a.workspace))
    elseif a.kind == "bind" and a.mode == "chord" then
      local ws = {}
      for _, e in ipairs(a.entries) do
        ws[#ws + 1] = e.key .. ":" .. e.workspace
      end
      out[#out + 1] = string.format("chord %d %s [%s]", a.key, a.submap, table.concat(ws, ","))
    elseif a.kind == "bind" then
      out[#out + 1] = string.format("bind %d->%s", a.key, tostring(a.workspace))
    else
      out[#out + 1] = string.format("focus %s(%s)", tostring(a.workspace), a.reason or "")
    end
  end
  return table.concat(out, " ")
end

--- The focus part of a plan's binds, one entry per (key, workspace), in the
--- order they take effect: what the old implementation produced.
local function focus_binds(actions)
  local out = {}
  for _, a in ipairs(actions) do
    if a.kind == "bind" and (a.mode == "focus" or a.mode == nil) then
      out[#out + 1] = { key = a.key, workspace = a.workspace }
    elseif a.kind == "bind" and a.mode == "switch" then
      for _, w in ipairs(a.workspaces) do
        out[#out + 1] = { key = a.key, workspace = w }
      end
    end
  end
  return out
end

local function mon(name, desc, focused, ws, windows)
  return {
    name = name,
    description = desc,
    focused = focused or false,
    active_workspace = ws and { name = ws, windows = windows or 0 } or nil,
    available_modes = {},
  }
end

local EDP = function(f, ws, w) return mon("eDP-1", "Laptop panel", f, ws, w) end
local DP = function(f, ws, w) return mon("DP-1", "Dell U2720Q", f, ws, w) end
local ACER = function(f, ws, w) return mon("DP-2", "Acer Technologies XB273U GX ABC", f, ws, w) end
local HDMI = function(f, ws, w) return mon("HDMI-A-1", "TV", f, ws, w) end

local POLICIES = {
  nomad = { primary = "internal", repair_stale = true },
  node = { primary_desc = "Acer Technologies XB273U GX", repair_stale = true },
  external = { primary = "external", repair_stale = true },
  norepair = { primary = "external", repair_stale = false },
}

-- Reference: the old implementation, run against a recording stub ----------

local function old_run(monitors, policy)
  local rules, binds, focuses = {}, {}, {}

  _G.hl = {
    workspace_rule = function(t)
      rules[#rules + 1] = { workspace = t.workspace, monitor = t.monitor, default = t.default == true }
    end,
    bind = function(keys, dsp)
      binds[#binds + 1] = { key = tonumber(keys:match("(%d)$")), workspace = dsp.workspace }
      return { remove = function() end }
    end,
    dsp = {
      focus = function(t)
        return { workspace = t.workspace }
      end,
    },
    dispatch = function(d)
      focuses[#focuses + 1] = tostring(d.workspace)
    end,
  }

  package.loaded["helpers.workspaces"] = nil
  package.loaded["helpers.notify"] = nil
  package.path = NEW_PATH .. ";" .. OLD_ROOT .. "/?.lua"
  local old = require("helpers.workspaces")
  package.path = NEW_PATH
  old.assign(monitors, policy)
  old.bind_focus(monitors)
  old.repair_stale(monitors, policy)
  return rules, binds, focuses
end

local function new_run(monitors, policy)
  local c = ctx_mod.read({ monitors = monitors, policy = policy })
  return plan.rules(c), plan.binds(c), plan.repair(c)
end

-- ctx ----------------------------------------------------------------------

test("ctx: snapshot is a plain copy, nil on_AC means AC, exclude drops a monitor", function()
  local live = EDP(true, "3", 2)
  live.available_modes = { { width = 2560, height = 1600, refresh_rate = 165.0 } }
  local c = ctx_mod.read({ monitors = { live, DP() }, policy = POLICIES.nomad })
  eq(#c.monitors, 2)
  eq(c.on_AC, true, "default on_AC")
  eq(c.monitors[1].active_workspace.name, "3")
  eq(c.monitors[1].available_modes[1].height, 1600)

  live.active_workspace.name = "9" -- later changes to the live object...
  eq(c.monitors[1].active_workspace.name, "3", "...must not leak into the snapshot")

  c = ctx_mod.read({ monitors = { EDP(), DP() }, policy = POLICIES.nomad, exclude = "DP-1", on_AC = false })
  eq(#c.monitors, 1, "excluded monitor is gone")
  eq(c.monitors[1].name, "eDP-1")
  eq(c.on_AC, false)
end)

-- plan: explicit behaviour -------------------------------------------------

test("rules: one monitor holds all ten workspaces, workspace 1 is default when repairing", function()
  local c = ctx_mod.read({ monitors = { EDP() }, policy = POLICIES.nomad })
  local s = show(plan.rules(c))
  eq(s:match("^rule 1@eDP%-1%*"), "rule 1@eDP-1*", "ws1 is default")
  eq(select(2, s:gsub("rule", "")), 10, "ten rules")
  eq(select(2, s:gsub("%*", "")), 1, "only ws1 default")
end)

test("rules: two monitors split 1-5 / 6-10; node picks the Acer as primary", function()
  local c = ctx_mod.read({ monitors = { EDP(), ACER() }, policy = POLICIES.node })
  local s = show(plan.rules(c))
  assert(s:find("rule 1@DP%-2%*"), s)
  assert(s:find("rule 6@eDP%-1%*"), s)
  assert(s:find("rule 10@eDP%-1"), s)
  eq(select(2, s:gsub("@DP%-2", "")), 5)
end)

test("rules: nomad keeps 1-5 on the internal panel, default keeps them on the external", function()
  local nomad = show(plan.rules(ctx_mod.read({ monitors = { DP(), EDP() }, policy = POLICIES.nomad })))
  assert(nomad:find("rule 1@eDP%-1"), nomad)
  local ext = show(plan.rules(ctx_mod.read({ monitors = { EDP(), DP() }, policy = POLICIES.external })))
  assert(ext:find("rule 1@DP%-1"), ext)
end)

test("binds: one monitor binds all ten; two switch 1-5 across both, other monitor first", function()
  local function flat(monitors)
    local out = {}
    for _, b in ipairs(focus_binds(plan.binds(ctx_mod.read({ monitors = monitors, policy = POLICIES.nomad })))) do
      out[#out + 1] = string.format("bind %d->%d", b.key, b.workspace)
    end
    return table.concat(out, " ")
  end
  eq(flat({ EDP() }), "bind 1->1 bind 2->2 bind 3->3 bind 4->4 bind 5->5 bind 6->6 bind 7->7 bind 8->8 bind 9->9 bind 0->10")
  eq(flat({ EDP(), DP() }), "bind 1->6 bind 1->1 bind 2->7 bind 2->2 bind 3->8 bind 3->3 bind 4->9 bind 4->4 bind 5->10 bind 5->5")
end)

test("layout: rules then binds; with no monitors there are no rules, but the keys stay bound", function()
  local c = ctx_mod.read({ monitors = { EDP(), DP() }, policy = POLICIES.nomad })
  local actions = plan.layout(c)
  eq(actions[1].kind, "rule")
  eq(actions[#actions].kind, "bind")

  -- Same as the old code: a momentary zero-monitor state (mid-hotplug) keeps
  -- the single-monitor binds rather than leaving the keyboard dead.
  local none = ctx_mod.read({ monitors = {}, policy = POLICIES.nomad })
  eq(#plan.rules(none), 0, "rules")
  eq(#focus_binds(plan.binds(none)), 10, "binds")
end)

test("repair: a stale empty monitor is moved to its own range", function()
  local c = ctx_mod.read({ monitors = { EDP(true, "3", 1), DP(false, "11", 0) }, policy = POLICIES.nomad })
  eq(show(plan.repair(c)), "focus 6(repair) focus 3(refocus)")
end)

test("repair: a stale monitor that has windows, or is on a valid workspace, is left alone", function()
  eq(#plan.repair(ctx_mod.read({ monitors = { EDP(true, "3", 1), DP(false, "11", 2) }, policy = POLICIES.nomad })), 0)
  eq(#plan.repair(ctx_mod.read({ monitors = { EDP(true, "3", 0), DP(false, "7", 0) }, policy = POLICIES.nomad })), 0)
end)

test("repair: if the focused monitor itself was repaired, refocus goes to the repaired workspace", function()
  local c = ctx_mod.read({ monitors = { EDP(true, "11", 0), DP(false, "8", 1) }, policy = POLICIES.nomad })
  eq(show(plan.repair(c)), "focus 1(repair) focus 1(refocus)")
end)

test("repair: does nothing when the policy turns it off", function()
  eq(#plan.repair(ctx_mod.read({ monitors = { EDP(true, "11", 0) }, policy = POLICIES.norepair })), 0)
end)

test("restore: only with exactly one monitor and something remembered", function()
  local one = ctx_mod.read({ monitors = { EDP() }, policy = POLICIES.nomad })
  local two = ctx_mod.read({ monitors = { EDP(), DP() }, policy = POLICIES.nomad })
  eq(show(plan.restore(one, "7")), "focus 7(restore)")
  eq(#plan.restore(one, nil), 0)
  eq(#plan.restore(two, "7"), 0)
end)

-- plan: any number of monitors, by rank ---------------------------------------

local layouts_mod = require("lib.layouts")

--- A saved-arrangements db with one setup covering these monitors.
--- ranks: { [description] = rank }
local function db_with(monitors, ranks)
  local db = layouts_mod.empty()
  local members, layout = {}, {}
  for _, m in ipairs(monitors) do
    members[#members + 1] = m.description
    layout[m.description] = { rank = ranks[m.description] }
  end
  db.setups[#db.setups + 1] = { members = members, layout = layout }
  return db
end

local function at(m, x)
  m.x = x
  return m
end

test("ranked: no saved rank puts the policy primary first, the rest left to right", function()
  local a, b, c = at(EDP(), 0), at(DP(), 2560), at(HDMI(), 1280)
  local order = plan.ranked({ a, b, c }, POLICIES.external, nil)
  eq(order[1].name, "DP-1", "primary first")
  eq(order[2].name, "eDP-1", "then by x")
  eq(order[3].name, "HDMI-A-1")
end)

test("ranked: saved ranks win, and a ranked monitor comes before an unranked one", function()
  local a, b, c = at(EDP(), 0), at(DP(), 1920), at(HDMI(), 3840)
  local db = db_with({ a, b, c }, { ["TV"] = 1, ["Dell U2720Q"] = 2 })
  local order = plan.ranked({ a, b, c }, POLICIES.nomad, db)
  eq(order[1].name, "HDMI-A-1")
  eq(order[2].name, "DP-1")
  eq(order[3].name, "eDP-1", "unranked last, even though it is the policy primary")
end)

test("rules: three monitors hold blocks 1-5, 6-10, 11-15 in rank order", function()
  local mons = { EDP(), DP(), HDMI() }
  local c = ctx_mod.read({ monitors = mons, policy = POLICIES.nomad })
  local s = show(plan.rules(c))
  assert(s:find("rule 1@eDP%-1%*"), s)
  assert(s:find("rule 6@DP%-1%*"), s)
  assert(s:find("rule 11@HDMI%-A%-1%*"), s)
  assert(s:find("rule 15@HDMI%-A%-1"), s)
  eq(select(2, s:gsub("rule", "")), 15)
  for _, a in ipairs(plan.rules(c)) do
    eq(a.persistent, true, "persistent " .. a.workspace)
  end
end)

test("rules: saved rank reorders the blocks", function()
  local mons = { EDP(), DP(), HDMI() }
  local c = ctx_mod.read({
    monitors = mons,
    policy = POLICIES.nomad,
    layouts = db_with(mons, { ["TV"] = 1, ["Dell U2720Q"] = 2, ["Laptop panel"] = 3 }),
  })
  local s = show(plan.rules(c))
  assert(s:find("rule 1@HDMI%-A%-1%*"), s)
  assert(s:find("rule 6@DP%-1%*"), s)
  assert(s:find("rule 11@eDP%-1%*"), s)
end)

test("binds: three monitors switch 1-5 across all, last block first, keys 6-0 unbound for focus", function()
  local c = ctx_mod.read({ monitors = { EDP(), DP(), HDMI() }, policy = POLICIES.nomad })
  local s = show(plan.binds(c))
  assert(s:find("switch 1%->11/6/1 switch 2%->12/7/2"), s)
  assert(s:find("switch 5%->15/10/5"), s)
  eq(select(2, s:gsub("switch", "")), 5)
  assert(not s:find("bind "), "no plain focus binds")
end)

test("binds: window moves are plain keys up to two monitors, a chord per monitor from three", function()
  local two = show(plan.binds(ctx_mod.read({ monitors = { EDP(), DP() }, policy = POLICIES.nomad })))
  assert(two:find("move 1%->1") and two:find("move 6%->6") and two:find("move 0%->10"), two)
  assert(not two:find("chord"), two)

  local three = show(plan.binds(ctx_mod.read({ monitors = { EDP(), DP(), HDMI() }, policy = POLICIES.nomad })))
  assert(not three:find("move "), "plain move keys would clash with the chord keys: " .. three)
  assert(three:find("chord 1 move%-1 %[1:1,2:2,3:3,4:4,5:5%]"), three)
  assert(three:find("chord 2 move%-2 %[1:6,2:7,3:8,4:9,5:10%]"), three)
  assert(three:find("chord 3 move%-3 %[1:11,2:12,3:13,4:14,5:15%]"), three)
end)

test("repair: a monitor is checked against its own block, whatever the count", function()
  local c = ctx_mod.read({
    monitors = { EDP(true, "3", 1), DP(false, "7", 1), HDMI(false, "3", 0) },
    policy = POLICIES.nomad,
  })
  -- the third monitor holds 11-15 and sits empty on 3: move it to 11, then go back to the focused one
  eq(show(plan.repair(c)), "focus 11(repair) focus 3(refocus)")
  local ok = ctx_mod.read({
    monitors = { EDP(true, "3", 1), DP(false, "7", 1), HDMI(false, "13", 0) },
    policy = POLICIES.nomad,
  })
  eq(#plan.repair(ok), 0)
end)

test("restore: still only with exactly one monitor", function()
  local three = ctx_mod.read({ monitors = { EDP(), DP(), HDMI() }, policy = POLICIES.nomad })
  eq(#plan.restore(three, "7"), 0)
end)

-- apply: the function binds, chords and moves ---------------------------------

local applier = require("systems.workspaces.apply")

--- A recording stand-in for Hyprland. Binds made with a function keep it, so a
--- test can "press" the key.
local function stub_host(active)
  local host = { log = {}, pressed = {}, submaps = {}, binds = {} }
  local current_submap = nil
  host.get_active_monitor = function() return active and { name = active } or nil end
  host.dsp = {
    focus = function(t) return { op = "focus", workspace = t.workspace, monitor = t.monitor } end,
    submap = function(name) return { op = "submap", name = name } end,
    window = { move = function(t) return { op = "move", workspace = t.workspace, follow = t.follow } end },
  }
  host.dispatch = function(d)
    local text = d.op .. ":" .. tostring(d.workspace or d.monitor or d.name)
    host.log[#host.log + 1] = text
  end
  host.bind = function(keys, what)
    local id = #host.binds + 1
    host.binds[id] = { keys = keys, what = what, submap = current_submap, removed = false }
    return { remove = function() host.binds[id].removed = true end }
  end
  host.define_submap = function(name, fn)
    current_submap = name
    fn()
    current_submap = nil
  end
  host.press = function(keys, submap)
    for _, b in ipairs(host.binds) do
      if b.keys == keys and b.submap == submap and not b.removed then
        if type(b.what) == "function" then
          b.what()
        else
          host.dispatch(b.what)
        end
      end
    end
  end
  return host
end

test("apply: a switch bind focuses every block, then returns to the monitor you were on", function()
  applier.reset()
  local host = stub_host("DP-1")
  applier.apply(plan.binds(ctx_mod.read({ monitors = { EDP(), DP() }, policy = POLICIES.nomad })), host)
  host.press("SUPER + 2")
  eq(table.concat(host.log, ","), "focus:7,focus:2,focus:DP-1")
end)

test("apply: a chord opens a submap; a key in it moves the window and leaves the submap", function()
  applier.reset()
  local host = stub_host("eDP-1")
  applier.apply(plan.binds(ctx_mod.read({ monitors = { EDP(), DP(), HDMI() }, policy = POLICIES.nomad })), host)

  host.press("SUPER + SHIFT + 3")
  eq(table.concat(host.log, ","), "submap:move-3")

  host.log = {}
  host.press("2", "move-3")
  eq(table.concat(host.log, ","), "move:12,submap:reset")

  host.log = {}
  host.press("Escape", "move-3")
  eq(table.concat(host.log, ","), "submap:reset")
  host.log = {}
  host.press("2", nil) -- the same key outside the submap does nothing
  eq(#host.log, 0)
end)

test("apply: re-applying removes every earlier bind, submap binds included", function()
  applier.reset()
  local host = stub_host("eDP-1")
  applier.apply(plan.binds(ctx_mod.read({ monitors = { EDP(), DP(), HDMI() }, policy = POLICIES.nomad })), host)
  local first = #host.binds
  applier.apply(plan.binds(ctx_mod.read({ monitors = { EDP() }, policy = POLICIES.nomad })), host)
  for i = 1, first do
    eq(host.binds[i].removed, true, "bind " .. i .. " (" .. host.binds[i].keys .. ") removed")
  end
  local live = 0
  for _, b in ipairs(host.binds) do
    if not b.removed then live = live + 1 end
  end
  eq(live, 20, "one monitor: ten focus + ten move binds")
end)

-- differential: new plan == old behaviour ----------------------------------

test("differential: rules, binds and repairs match the old implementation", function()
  if not OLD_AVAILABLE then
    print("      (skipped: old implementation not found at " .. OLD_ROOT .. ")")
    return
  end
  local states = {
    false, -- no active workspace
    { "1", 0 }, { "11", 0 }, { "11", 2 }, { "7", 0 }, { "3", 1 }, { "6", 0 },
  }
  local builders = { EDP, DP, ACER, HDMI }

  -- The old code handled at most two monitors (a third got no workspaces),
  -- so only one- and two-monitor sets are compared. Three or more are the
  -- explicit tests above.
  local sets = { {}, { 1 }, { 2 }, { 1, 2 }, { 2, 1 }, { 1, 3 }, { 3, 1 } }
  local cases = 0

  for _, set in ipairs(sets) do
    for _, policy in pairs(POLICIES) do
      -- every combination of workspace states across the monitors in the set
      local combos = { {} }
      for _ = 1, #set do
        local nxt = {}
        for _, combo in ipairs(combos) do
          for si = 1, #states do
            local copy = { table.unpack(combo) }
            copy[#copy + 1] = si
            nxt[#nxt + 1] = copy
          end
        end
        combos = nxt
      end

      for _, combo in ipairs(combos) do
        for focus = 0, #set do
          local function build()
            local monitors = {}
            for i, which in ipairs(set) do
              local st = states[combo[i]]
              monitors[#monitors + 1] = builders[which](focus == i, st and st[1] or nil, st and st[2] or nil)
            end
            return monitors
          end

          local old_rules, old_binds, old_focus = old_run(build(), policy)
          local new_rules, new_binds, new_repair = new_run(build(), policy)

          local label = string.format("set=%s policy=%s combo=%s focus=%d", table.concat(set, ","),
            policy.primary or policy.primary_desc, table.concat(combo, ","), focus)

          eq(#new_rules, #old_rules, "rule count " .. label)
          for i, r in ipairs(old_rules) do
            eq(new_rules[i].workspace, r.workspace, "rule ws " .. label)
            eq(new_rules[i].monitor, r.monitor, "rule monitor " .. label)
            eq(new_rules[i].default, r.default, "rule default " .. label)
          end

          local new_focus = focus_binds(new_binds)
          eq(#new_focus, #old_binds, "bind count " .. label)
          for i, b in ipairs(old_binds) do
            eq(new_focus[i].key, b.key, "bind key " .. label)
            eq(new_focus[i].workspace, b.workspace, "bind ws " .. label)
          end

          -- Repairs: identical focus moves. The final refocus is compared
          -- only when the focused monitor was not itself repaired (the old
          -- code, tested against a static stub, cannot see its own repair).
          local repairs = {}
          for _, a in ipairs(new_repair) do
            if a.reason == "repair" then
              repairs[#repairs + 1] = tostring(a.workspace)
            end
          end
          for i, ws in ipairs(repairs) do
            eq(old_focus[i], ws, "repair #" .. i .. " " .. label)
          end
          eq(#old_focus >= #repairs, true, "old has at least the repairs " .. label)

          local focused_repaired = false
          if #repairs > 0 then
            local primary, secondary = plan.roles(ctx_mod.read({ monitors = build(), policy = policy }).monitors, policy)
            for _, a in ipairs(new_repair) do
              if a.reason == "repair" then
                local role = (a.workspace == "6") and secondary or primary
                if role and role.focused then
                  focused_repaired = true
                end
              end
            end
          end
          if not focused_repaired then
            eq(#new_repair, #old_focus, "total focus count " .. label)
            eq(tostring((new_repair[#new_repair] or {}).workspace), tostring(old_focus[#old_focus]), "refocus " .. label)
          end

          cases = cases + 1
        end
      end
    end
  end

  assert(cases > 1000, "expected many cases, ran " .. cases)
  print(string.format("      (%d differential cases)", cases))
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
