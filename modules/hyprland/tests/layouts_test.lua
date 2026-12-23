-- Tests for lib/layouts.lua: saved arrangements, conflicts, snapshots.
-- Run from the repo root:
--   lua modules/hyprland/tests/layouts_test.lua

package.path = "modules/hyprland/lua/?.lua;modules/hyprland/lua/?/init.lua;" .. package.path

local layouts = require("lib.layouts")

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

local function item(desc, w, h)
  return { desc = desc, name = desc, w = w or 1920, h = h or 1080 }
end

local function at(placed, desc)
  local r = placed[desc]
  return r.x .. "," .. r.y
end

-- parsing ------------------------------------------------------------------------------

test("parse_mode", function()
  local w, h, r = layouts.parse_mode("2560x1440@59.95")
  eq(w, 2560); eq(h, 1440); eq(r, 59.95)
  w, h, r = layouts.parse_mode("1920x1080")
  eq(w, 1920); eq(r, nil, "refresh may be left out")
  for _, bad in ipairs({ "", "1920", "1920x", "x1080", "1920x1080@", "1920x1080@fast", "1920x1080@1.2.3", 5, "1920X1080" }) do
    eq(layouts.parse_mode(bad), nil, "accepted " .. tostring(bad))
  end
end)

test("parse_position: sides, coordinates, auto", function()
  local p = layouts.parse_position("right-of:Dell Inc. U2720Q ABC")
  eq(p.kind, "side"); eq(p.side, "right-of"); eq(p.ref, "Dell Inc. U2720Q ABC", "descriptions may have spaces and dots")
  p = layouts.parse_position("below:a:b")
  eq(p.ref, "a:b", "and colons")
  p = layouts.parse_position("-10,20")
  eq(p.kind, "absolute"); eq(p.x, -10); eq(p.y, 20)
  eq(layouts.parse_position("auto").kind, "auto")
  for _, bad in ipairs({ "", "right-of:", "next-to:x", "10", "10,", "1.5,2", "auto:x", "RIGHT-OF:x", 5 }) do
    local parsed, err = layouts.parse_position(bad)
    eq(parsed, nil, "accepted " .. tostring(bad))
    assert(err, "no reason for " .. tostring(bad))
  end
end)

-- the saved data ----------------------------------------------------------------------------

local function good()
  return {
    monitors = { A = { mode = "1920x1080@60", scale = 1 } },
    setups = { { members = { "B", "A" }, primary = "A", layout = { A = { position = "0,0", rank = 1 }, B = { position = "right-of:A", rank = 2 } } } },
  }
end

test("check: a good file is accepted and members are sorted", function()
  local db, err = layouts.check(good())
  eq(err, nil)
  eq(db.setups[1].members[1], "A")
  eq(db.monitors.A.scale, 1)
  eq(db.setups[1].layout.B.rank, 2)
  local empty = layouts.check({})
  eq(#empty.setups, 0, "an empty object is an empty database")
end)

test("check: every kind of wrong is refused with a reason", function()
  local cases = {
    function(d) d.monitors.A.mode = "big" end,
    function(d) d.monitors.A.scale = 0 end,
    function(d) d.monitors.A.scale = "2" end,
    function(d) d.monitors = 5 end,
    function(d) d.monitors.A = true end,
    function(d) d.setups = 5 end,
    function(d) d.setups[1].members = {} end,
    function(d) d.setups[1].members = { "A", "A" } end,
    function(d) d.setups[1].members = { "A", 3 } end,
    function(d) d.setups[1].primary = "Z" end,
    function(d) d.setups[1].layout.Z = { position = "0,0" } end,
    function(d) d.setups[1].layout.B.position = "nowhere" end,
    function(d) d.setups[1].layout.B.position = "right-of:Z" end,
    function(d) d.setups[1].layout.B.rank = 0 end,
    function(d) d.setups[1].layout.B.rank = 1.5 end,
    function(d) d.setups[1].layout.B.rank = "2" end,
    function(d) d.setups[1].layout.B = 5 end,
  }
  for i, mutate in ipairs(cases) do
    local data = good()
    mutate(data)
    local db, err = layouts.check(data)
    eq(db, nil, "case " .. i .. " accepted")
    assert(type(err) == "string" and err ~= "", "case " .. i .. " has no reason")
  end
  eq(layouts.check("text"), nil)
end)

-- finding the setup ----------------------------------------------------------------------------

test("find_setup: exact, then the largest subset as a base, then nothing", function()
  local db = layouts.empty()
  db.setups = {
    { members = { "A", "B" }, layout = {} },
    { members = { "A", "B", "C" }, layout = {} },
    { members = { "A", "Z" }, layout = {} },
  }
  local s, how = layouts.find_setup(db, { "C", "B", "A" })
  eq(#s.members, 3); eq(how, "exact", "order does not matter")
  s, how = layouts.find_setup(db, { "A", "B" })
  eq(#s.members, 2); eq(how, "exact")
  s, how = layouts.find_setup(db, { "A", "B", "D" })
  eq(#s.members, 2, "the largest saved setup that is all connected"); eq(how, "base")
  s, how = layouts.find_setup(db, { "A", "B", "C", "D" })
  eq(#s.members, 3); eq(how, "base")
  s, how = layouts.find_setup(db, { "X", "Y" })
  eq(s, nil); eq(how, nil)
  s = layouts.find_setup(db, { "B", "Z" })
  eq(s, nil, "a setup with a monitor that is not here is no base")
end)

test("ambiguous: empty or repeated descriptions", function()
  eq(layouts.ambiguous({ "A", "B" }), false)
  eq(layouts.ambiguous({ "A", "A" }), true)
  eq(layouts.ambiguous({ "A", "" }), true)
  eq(layouts.ambiguous({}), false)
end)

-- arranging ------------------------------------------------------------------------------------------

test("arrange: sides touch, tops aligned", function()
  local layout = { B = { position = "right-of:A" }, C = { position = "below:A" }, D = { position = "left-of:A" }, E = { position = "above:A" } }
  local p, problems = layouts.arrange({ item("A", 1000, 500), item("B", 800, 400), item("C", 600, 300), item("D", 200, 100), item("E", 300, 150) }, layout)
  eq(#problems, 0)
  -- the top-left is shifted to 0,0: E is 150 above A, D is 200 left of A
  eq(at(p, "E"), "200,0")
  eq(at(p, "D"), "0,150")
  eq(at(p, "A"), "200,150")
  eq(at(p, "B"), "1200,150")
  eq(at(p, "C"), "200,650")
end)

test("arrange: chains, in any order of the list", function()
  local layout = { C = { position = "right-of:B" }, B = { position = "right-of:A" } }
  for _, order in ipairs({ { "A", "B", "C" }, { "C", "B", "A" }, { "B", "C", "A" } }) do
    local items = {}
    for _, d in ipairs(order) do items[#items + 1] = item(d, 100, 100) end
    local p, problems = layouts.arrange(items, layout)
    eq(#problems, 0)
    eq(p.A.x, 0); eq(p.B.x, 100); eq(p.C.x, 200)
  end
end)

test("arrange: absolute positions, normalised so the top-left is 0,0", function()
  local p = layouts.arrange({ item("A", 100, 100), item("B", 100, 100) }, { A = { position = "-50,-20" }, B = { position = "100,30" } })
  eq(at(p, "A"), "0,0")
  eq(at(p, "B"), "150,50")
end)

test("arrange: monitors with no entry go right of everything, in order", function()
  local p, problems = layouts.arrange({ item("A", 100, 100), item("B", 200, 100), item("C", 300, 100) }, { A = { position = "0,0" } })
  eq(#problems, 0)
  eq(p.B.x, 100); eq(p.C.x, 300)
  p = layouts.arrange({ item("A", 100, 100), item("B", 200, 100) }, {})
  eq(p.A.x, 0, "with nothing saved, the first is at the origin"); eq(p.B.x, 100)
end)

test("arrange: a monitor placed against a new (automatic) one still resolves", function()
  local p, problems = layouts.arrange({ item("A", 100, 100), item("B", 100, 100), item("C", 100, 100) }, { A = { position = "0,0" }, C = { position = "below:B" } })
  eq(#problems, 0)
  eq(at(p, "B"), "100,0")
  eq(at(p, "C"), "100,100")
end)

test("arrange: a reference to a monitor that is not there falls back, and says so", function()
  local p, problems = layouts.arrange({ item("A", 100, 100), item("B", 100, 100) }, { A = { position = "0,0" }, B = { position = "right-of:Gone" } })
  eq(#problems, 1)
  eq(problems[1].kind, "dangling"); eq(problems[1].desc, "B"); eq(problems[1].other, "Gone")
  eq(at(p, "B"), "100,0", "placed automatically")
end)

test("arrange: a cycle falls back, and says so", function()
  local p, problems = layouts.arrange({ item("A", 100, 100), item("B", 100, 100) }, { A = { position = "right-of:B" }, B = { position = "right-of:A" } })
  local kinds = {}
  for _, pr in ipairs(problems) do kinds[pr.kind] = true end
  eq(kinds.cycle, true)
  assert(p.A and p.B, "both still placed")
end)

test("arrange: overlaps are found, and touching is not overlapping", function()
  local _, problems = layouts.arrange({ item("A", 100, 100), item("B", 100, 100) }, { A = { position = "0,0" }, B = { position = "100,0" } })
  eq(#problems, 0, "edge to edge")
  _, problems = layouts.arrange({ item("A", 100, 100), item("B", 100, 100) }, { A = { position = "0,0" }, B = { position = "99,0" } })
  eq(#problems, 1); eq(problems[1].kind, "overlap")
  _, problems = layouts.arrange({ item("A", 100, 100), item("B", 100, 100) }, { A = { position = "0,0" }, B = { position = "0,0" } })
  eq(#problems, 1, "exactly on top")
  _, problems = layouts.arrange({ item("A", 100, 100), item("B", 100, 100) }, { A = { position = "0,0" }, B = { position = "100,100" } })
  eq(#problems, 0, "corner to corner")
end)

test("arrange: two monitors claiming the same side of the same monitor overlap", function()
  local _, problems = layouts.arrange({ item("A"), item("B"), item("C") }, { B = { position = "right-of:A" }, C = { position = "right-of:A" } })
  eq(#problems, 1); eq(problems[1].kind, "overlap")
end)

test("arrange: the same input always gives the same result", function()
  local items = { item("A"), item("B"), item("C"), item("D") }
  local layout = { B = { position = "right-of:A" }, D = { position = "above:C" } }
  local first = layouts.arrange(items, layout)
  for _ = 1, 20 do
    local again = layouts.arrange(items, layout)
    for _, d in ipairs({ "A", "B", "C", "D" }) do
      eq(at(again, d), at(first, d), d)
    end
  end
end)

-- editing -----------------------------------------------------------------------------------------------

local function two() return { item("L", 1920, 1080), item("D", 2560, 1440) } end
local function three() return { item("L"), item("D"), item("G") } end

test("set_position: a free place is taken, and the old database is untouched", function()
  local db = layouts.empty()
  local out, problem = layouts.set_position(db, two(), "D", "left-of:L")
  eq(problem, nil)
  eq(#db.setups, 0, "the original is not changed")
  eq(#out.setups, 1)
  eq(out.setups[1].layout.D.position, "left-of:L")
  local p = layouts.arrange(two(), out.setups[1].layout)
  eq(p.D.x, 0); eq(p.L.x, 2560)
end)

test("set_position: refuses what cannot work, without a conflict", function()
  local db = layouts.empty()
  for _, case in ipairs({
    { "D", "somewhere" }, { "D", "right-of:D" }, { "D", "right-of:Nope" }, { "Nope", "0,0" },
  }) do
    local out, problem = layouts.set_position(db, two(), case[1], case[2])
    eq(out, nil, case[2])
    eq(problem.kind, "invalid", case[2])
  end
end)

test("set_position: a taken place is a conflict naming both, with the options", function()
  local db = layouts.empty()
  db = layouts.set_position(db, three(), "D", "right-of:L")
  local out, problem = layouts.set_position(db, three(), "G", "right-of:L")
  eq(out, nil)
  eq(problem.kind, "conflict")
  eq(problem.subject, "G"); eq(problem.other, "D")
  eq(table.concat(problem.options, ","), "replace,insert", "both are on the same side of the same monitor")
end)

test("set_position: replace takes the place and sends the other to the far right", function()
  local db = layouts.set_position(layouts.empty(), three(), "D", "right-of:L")
  local out, problem = layouts.set_position(db, three(), "G", "right-of:L", "replace")
  eq(problem, nil)
  local p, problems = layouts.arrange(three(), out.setups[1].layout)
  eq(#problems, 0)
  eq(p.G.x, p.L.x + p.L.w, "G is beside L")
  eq(p.D.x, p.G.x + p.G.w, "D went to the far right")
end)

test("set_position: insert takes the place and puts the other beside it", function()
  local db = layouts.set_position(layouts.empty(), three(), "D", "right-of:L")
  local out, problem = layouts.set_position(db, three(), "G", "right-of:L", "insert")
  eq(problem, nil)
  eq(out.setups[1].layout.D.position, "right-of:G")
  local p, problems = layouts.arrange(three(), out.setups[1].layout)
  eq(#problems, 0)
  eq(p.D.x, p.G.x + p.G.w)
end)

test("set_position: insert is not offered when the other is not in the same slot", function()
  local db = layouts.set_position(layouts.empty(), three(), "D", "0,0")
  local _, problem = layouts.set_position(db, three(), "G", "0,0")
  eq(problem.kind, "conflict")
  eq(table.concat(problem.options, ","), "replace")
  local out, problem2 = layouts.set_position(db, three(), "G", "0,0", "insert")
  eq(out, nil)
  eq(problem2.kind, "invalid")
  local out2, problem3 = layouts.set_position(db, three(), "G", "0,0", "bogus")
  eq(out2, nil)
  eq(problem3.kind, "invalid")
end)

test("set_position: a conflict changes nothing", function()
  local db = layouts.set_position(layouts.empty(), three(), "D", "right-of:L")
  local before = require("core.json").encode(db)
  layouts.set_position(db, three(), "G", "right-of:L")
  eq(require("core.json").encode(db), before)
end)

test("set_position: a new monitor joins a saved setup without disturbing it", function()
  -- {L, D} is saved with D on the left; G is plugged in too
  local db = layouts.set_position(layouts.empty(), two(), "D", "left-of:L")
  local out = layouts.set_position(db, three(), "G", "below:L")
  eq(#out.setups, 2, "a setup for the three, the pair stays as it was")
  eq(#out.setups[1].members, 2)
  local setup = layouts.find_setup(out, { "L", "D", "G" })
  eq(setup.layout.D.position, "left-of:L", "D kept its place from the base")
  eq(setup.layout.G.position, "below:L")
end)

test("set_position: auto clears the saved place", function()
  local db = layouts.set_position(layouts.empty(), two(), "D", "left-of:L")
  local out = layouts.set_position(db, two(), "D", "auto")
  eq(out.setups[1].layout.D.position, nil)
end)

test("set_device, set_rank, forget_setup", function()
  local db = layouts.set_device(layouts.empty(), "D", "scale", 1.25)
  eq(db.monitors.D.scale, 1.25)
  db = layouts.set_device(db, "D", "mode", "2560x1440@60")
  db = layouts.set_device(db, "D", "scale", nil)
  eq(db.monitors.D.scale, nil); eq(db.monitors.D.mode, "2560x1440@60")
  db = layouts.set_device(db, "D", "mode", nil)
  eq(db.monitors.D, nil, "an empty entry is dropped")

  db = layouts.set_rank(layouts.empty(), { "L", "D" }, "D", 1)
  eq(db.setups[1].layout.D.rank, 1)
  local out, removed = layouts.forget_setup(db, { "D", "L" })
  eq(removed, true); eq(#out.setups, 0); eq(#db.setups, 1, "not in place")
  _, removed = layouts.forget_setup(db, { "L" })
  eq(removed, false)
end)

-- snapshot -----------------------------------------------------------------------------------------------

test("snapshot: monitors edge to edge are saved relative, others as coordinates", function()
  local live = {
    { desc = "L", x = 0, y = 0, w = 1920, h = 1080 },
    { desc = "D", x = 1920, y = 0, w = 2560, h = 1440 },
    { desc = "G", x = 0, y = 1080, w = 1920, h = 1080 },
    { desc = "O", x = 5000, y = 77, w = 100, h = 100 },
  }
  local out = layouts.snapshot(layouts.empty(), live)
  local layout = out.setups[1].layout
  eq(layout.L.position, "0,0")
  eq(layout.D.position, "right-of:L")
  eq(layout.G.position, "below:L")
  eq(layout.O.position, "5000,77", "not touching anything: coordinates")
  eq(layout.L.rank, 1); eq(layout.D.rank, 2); eq(layout.O.rank, 4)
end)

test("snapshot: it reproduces the layout it was taken from", function()
  local items = { item("L", 1920, 1080), item("D", 2560, 1440), item("G", 1920, 1080) }
  local layout = { D = { position = "left-of:L" }, G = { position = "below:L" } }
  local placed = layouts.arrange(items, layout)
  local live = {}
  for _, it in ipairs(items) do
    local r = placed[it.desc]
    live[#live + 1] = { desc = it.desc, x = r.x, y = r.y, w = r.w, h = r.h }
  end
  local db = layouts.snapshot(layouts.empty(), live)
  local again = layouts.arrange(items, db.setups[1].layout)
  for _, it in ipairs(items) do
    eq(at(again, it.desc), at(placed, it.desc), it.desc)
  end
  local checked, err = layouts.check(require("core.json").decode(require("core.json").encode(db)))
  eq(err, nil, "what it writes is a valid file")
  assert(checked)
end)

test("snapshot: replaces the setup for the same monitors, keeps the others", function()
  local live = { { desc = "L", x = 0, y = 0, w = 100, h = 100 }, { desc = "D", x = 100, y = 0, w = 100, h = 100 } }
  local db = layouts.snapshot(layouts.empty(), live)
  live[2].x = 0; live[2].y = 100
  db = layouts.snapshot(db, live)
  eq(#db.setups, 1)
  eq(db.setups[1].layout.D.position, "below:L")
  db = layouts.snapshot(db, { { desc = "L", x = 0, y = 0, w = 100, h = 100 } })
  eq(#db.setups, 2, "another combination is another setup")
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
