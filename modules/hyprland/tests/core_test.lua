-- Plain-Lua tests for core/. Run from the repo root:
--   lua modules/hyprland/tests/core_test.lua
-- No Hyprland needed: the sink, clock and `hl` API are injected.

package.path = "modules/hyprland/lua/?.lua;" .. package.path

local json = require("core.json")
local rules = require("core.rules")
local ops = require("core.ops")

local passed, failed = 0, 0

local function test(name, fn)
  ops.reset()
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

--- Run with a captured sink and a debug file; returns the captured lines.
local function harness(debug_file)
  local lines, notices = {}, {}
  ops.configure({
    read_rules = function()
      return debug_file or ""
    end,
    sink = function(line)
      lines[#lines + 1] = line
    end,
    notify = function(text)
      notices[#notices + 1] = text
    end,
    now = function()
      return "T"
    end,
  })
  return lines, notices
end

-- json ---------------------------------------------------------------------

test("json: scalars and escaping", function()
  eq(json.encode("a\"b\n\t\\"), [["a\"b\n\t\\"]])
  eq(json.encode(3), "3")
  eq(json.encode(2.5), "2.5")
  eq(json.encode(true), "true")
  eq(json.encode(nil), "null")
  eq(json.encode(0 / 0), "null", "nan")
  eq(json.encode(math.huge), "null", "inf")
end)

test("json: arrays, objects, sorted keys, leading keys", function()
  eq(json.encode({ 1, 2, 3 }), "[1,2,3]")
  eq(json.encode({}), "[]")
  eq(json.encode({ b = 1, a = { 2 } }), [[{"a":[2],"b":1}]])
  eq(json.encode({ b = 1, a = 2, c = 3 }, { "c", "b" }), [[{"c":3,"b":1,"a":2}]])
end)

test("json: functions, cycles and depth never raise", function()
  eq(json.encode(print):sub(1, 10), '"function:', "function")
  local cyc = {}
  cyc.self = cyc
  assert(json.encode(cyc):find("max depth"), "cycle")
end)

-- rules --------------------------------------------------------------------

test("rules: globs, comments, last match wins, problems", function()
  local parsed, problems = rules.parse([[
# comment
workspaces.*   debug
workspaces.plan trace   # trailing comment
display.apply  off
nonsense
x.y            loud
]])
  eq(#parsed, 3, "rule count")
  eq(#problems, 2, "problem count")
  eq(rules.level_for(parsed, "workspaces.apply"), rules.LEVELS.debug)
  eq(rules.level_for(parsed, "workspaces.plan"), rules.LEVELS.trace, "later rule wins")
  eq(rules.level_for(parsed, "display.apply"), rules.LEVELS.off)
  eq(rules.level_for(parsed, "power.set"), nil, "no match")
  eq(rules.level_for(parsed, "workspacesXplan"), nil, "dot is literal")
end)

-- ops ----------------------------------------------------------------------

test("ops: default level shows info, hides debug", function()
  local lines = harness("")
  local run = ops.op("a.run", function()
    ops.info("shown")
    ops.debug("hidden")
  end)
  run()
  eq(#lines, 1, "records")
  assert(lines[1]:find('"msg":"shown"'), lines[1])
end)

test("ops: enabling a parent shows its children", function()
  local lines = harness("a.* debug")
  local child = ops.op("a.child", function()
    ops.debug("from child")
  end)
  local parent = ops.op("b.parent", function()
    child()
  end)
  parent()
  eq(#lines, 1, "child matched by its own rule")

  lines = harness("b.parent debug")
  child = ops.op("a.child", function()
    ops.debug("from child")
  end)
  parent = ops.op("b.parent", function()
    child()
  end)
  parent()
  eq(#lines, 1, "child inherits the parent's level")
  assert(lines[1]:find('"path":"b.parent>a.child"'), lines[1])
  assert(lines[1]:find('"op":"a.child"'), lines[1])
end)

test("ops: a deeper rule overrides a shallower one", function()
  local lines = harness("b.parent debug\na.child off")
  local child = ops.op("a.child", function()
    ops.info("quiet")
    ops.debug("quiet")
  end)
  local parent = ops.op("b.parent", function()
    ops.debug("loud")
    child()
  end)
  parent()
  eq(#lines, 1, "only the parent's own record")
  assert(lines[1]:find("loud"), lines[1])
end)

test("ops: enabling only a child leaves the parent quiet", function()
  local lines = harness("a.child debug")
  local child = ops.op("a.child", function()
    ops.debug("child")
  end)
  local parent = ops.op("b.parent", function()
    ops.debug("parent")
    child()
  end)
  parent()
  eq(#lines, 1)
  assert(lines[1]:find('"msg":"child"'), lines[1])
end)

test("ops: the debug file is re-read, so edits apply on the next event", function()
  local lines = harness("")
  local text = ""
  ops.configure({
    read_rules = function()
      return text
    end,
  })
  local run = ops.op("a.run", function()
    ops.debug("d")
  end)
  run()
  eq(#lines, 0, "off at first")
  text = "a.run debug"
  run()
  eq(#lines, 1, "on after the file changed")
end)

test("ops: a bad debug-file line is reported once, not every event", function()
  local lines = harness("garbage")
  local run = ops.op("a.run", function() end)
  run()
  run()
  eq(#lines, 1, "records")
  assert(lines[1]:find("debug file"), lines[1])
end)

test("ops: root error is logged once with the failing path and notified once", function()
  local lines, notices = harness("")
  local inner = ops.op("a.inner", function()
    error("boom")
  end)
  local outer = ops.op("b.outer", function()
    inner()
    ops.info("never reached")
  end)
  local result = outer()
  eq(result, nil, "swallowed at the root")
  eq(#lines, 1, "records")
  assert(lines[1]:find('"level":"error"'), lines[1])
  assert(lines[1]:find('"path":"b.outer>a.inner"'), lines[1])
  assert(lines[1]:find("boom"), lines[1])
  eq(#notices, 1, "notifications")
  assert(notices[1]:find("a.inner"), notices[1])
end)

test("ops: errors are logged even when the operation is switched off", function()
  local lines = harness("a.run off")
  ops.op("a.run", function()
    error("x")
  end)()
  eq(#lines, 1)
end)

test("ops: an explicit ops.error() is logged even when the operation is off", function()
  local lines = harness("a.run off")
  ops.op("a.run", function()
    ops.info("silenced")
    ops.error("kept")
  end)()
  eq(#lines, 1)
  assert(lines[1]:find('"msg":"kept"'), lines[1])
end)

test("ops: the stack is clean after an error", function()
  local lines = harness("")
  local bad = ops.op("a.bad", function()
    error("x")
  end)
  local good = ops.op("a.good", function()
    ops.info("ok")
  end)
  bad()
  good()
  assert(lines[2]:find('"path":"a.good"'), lines[2])
end)

test("ops: arguments and return values pass through", function()
  harness("")
  local add = ops.op("m.add", function(a, b)
    return a + b, "extra"
  end)
  local sum, extra = add(2, 3)
  eq(sum, 5)
  eq(extra, "extra")
end)

test("ops: names() lists what can be filtered", function()
  ops.op("z.last", function() end)
  ops.op("a.first", function() end)
  eq(table.concat(ops.names(), ","), "a.first,z.last")
end)

test("ops: on/after/every need operations and pass arguments", function()
  harness("")
  local seen = {}
  ops.configure({
    hl = {
      on = function(event, fn)
        seen.event, seen.handler = event, fn
      end,
      timer = function(fn, opts)
        seen[opts.type] = { fn = fn, timeout = opts.timeout }
      end,
    },
  })
  local got
  local handler = ops.op("e.handler", function(arg)
    got = arg
  end)

  ops.on("monitor.removed", handler)
  seen.handler("mon")
  eq(seen.event, "monitor.removed")
  eq(got, "mon", "event argument")

  ops.after(200, handler)
  eq(seen.oneshot.timeout, 200)
  ops.every(1000, handler)
  eq(seen["repeat"].timeout, 1000)

  local ok = pcall(ops.on, "x", function() end)
  eq(ok, false, "a plain function is rejected")
end)

test("ops: every record is a single line of valid structure", function()
  local lines = harness("a.run trace")
  ops.op("a.run", function()
    ops.trace("state", { monitors = { { name = "eDP-1", w = 2560 } }, on_AC = true, note = 'q"uote\n' })
  end)()
  eq(#lines, 1)
  assert(not lines[1]:find("\n"), "multi-line record")
  eq(lines[1]:sub(1, 1), "{")
  eq(lines[1]:sub(-1), "}")
end)

-- log rotation -----------------------------------------------------------------------

local function tmpdir()
  local handle = io.popen("mktemp -d")
  local dir = handle:read("l")
  handle:close()
  return dir
end

local function read(path)
  local file = io.open(path, "r")
  if not file then
    return nil
  end
  local text = file:read("a")
  file:close()
  return text
end

local function write(path, text)
  local file = assert(io.open(path, "w"))
  file:write(text)
  file:close()
end

local function ls(dir)
  local handle = io.popen("ls -1 '" .. dir .. "'")
  local out = {}
  for name in handle:lines() do
    out[#out + 1] = name
  end
  handle:close()
  return table.concat(out, ",")
end

local function log_to(dir, day, text)
  ops.configure({
    state_dir = dir,
    today = function()
      return day
    end,
    now = function()
      return day .. "T12:00:00"
    end,
    read_rules = function()
      return ""
    end,
  })
  local op = ops.op("rot.test", function()
    ops.info(text)
  end)
  op()
end

test("rotation: a log from an earlier day is renamed to alexos-<day>.jsonl, and a new day starts fresh", function()
  local dir = tmpdir()
  write(dir .. "/alexos.jsonl", '{"ts":"2026-12-20T10:00:00","level":"info","msg":"old"}\n')

  log_to(dir, "2026-12-21", "new")

  eq(ls(dir), "alexos-2026-12-20.jsonl,alexos.jsonl")
  assert(read(dir .. "/alexos-2026-12-20.jsonl"):find('"old"'), "archive keeps the old record")
  local live = read(dir .. "/alexos.jsonl")
  assert(live:find('"new"') and not live:find('"old"'), "live file holds only today")
end)

test("rotation: the same day keeps appending to one file", function()
  local dir = tmpdir()
  write(dir .. "/alexos.jsonl", '{"ts":"2026-12-21T10:00:00","level":"info","msg":"first"}\n')

  log_to(dir, "2026-12-21", "second")

  eq(ls(dir), "alexos.jsonl")
  local live = read(dir .. "/alexos.jsonl")
  assert(live:find('"first"') and live:find('"second"'), "both records in the live file")
end)

test("rotation: crossing midnight while running rotates on the next write", function()
  local dir = tmpdir()
  log_to(dir, "2026-12-21", "evening")
  log_to(dir, "2026-12-21", "late evening")
  eq(ls(dir), "alexos.jsonl", "nothing rotated within the day")

  log_to(dir, "2026-12-22", "morning")

  eq(ls(dir), "alexos-2026-12-21.jsonl,alexos.jsonl")
  local archived = read(dir .. "/alexos-2026-12-21.jsonl")
  assert(archived:find("evening") and archived:find("late evening"), "yesterday's records archived")
  local live = read(dir .. "/alexos.jsonl")
  assert(live:find("morning") and not live:find("evening"), "live file is today only")
end)

test("rotation: an archive for that day already exists, so a numbered name is used and nothing is lost", function()
  local dir = tmpdir()
  write(dir .. "/alexos-2026-12-20.jsonl", "keep me\n")
  write(dir .. "/alexos.jsonl", '{"ts":"2026-12-20T10:00:00","msg":"again"}\n')

  log_to(dir, "2026-12-21", "new")

  eq(read(dir .. "/alexos-2026-12-20.jsonl"), "keep me\n")
  assert(read(dir .. "/alexos-2026-12-20-1.jsonl"):find("again"), "numbered archive")
end)

test("records name the operation path in a 'path' field", function()
  local lines = harness("")
  local op = ops.op("outer", function()
    ops.info("hello")
  end)
  op()
  assert(lines[1]:find('"path":"outer"'), lines[1])
  assert(lines[1]:find('"ts"') < lines[1]:find('"path"'), "ts before path")
  assert(lines[1]:find('"path"') < lines[1]:find('"msg"'), "path before msg")
end)

-- json.decode -----------------------------------------------------------------

test("json.decode: scalars, nesting, whitespace", function()
  eq(json.decode("3"), 3)
  eq(json.decode("-2.5e2"), -250)
  eq(json.decode("true"), true)
  eq(json.decode("false"), false)
  eq(json.decode("null"), nil)
  eq(json.decode('  "a b"  '), "a b")
  local v = json.decode('{"a": [1, 2, {"b": "c"}], "d": {}, "e": []}')
  eq(v.a[1], 1)
  eq(v.a[3].b, "c")
  eq(next(v.d), nil, "empty object")
  eq(#v.e, 0, "empty array")
end)

test("json.decode: null drops the key", function()
  local v = json.decode('{"a":null,"b":1}')
  eq(v.a, nil)
  eq(v.b, 1)
end)

test("json.decode: string escapes and unicode", function()
  eq(json.decode([["a\"b\\c\/d\n\t\r\b\f"]]), 'a"b\\c/d\n\t\r\b\f')
  eq(json.decode([["\u00e9"]]), "é")
  eq(json.decode([["\u20ac"]]), "€")
  eq(json.decode([["\ud83d\ude00"]]), "😀", "surrogate pair")
end)

test("json.decode: reads back what encode wrote", function()
  local value = { name = "x\ny", list = { 1, 2.5, true }, nested = { ["until"] = 1797957200, paused = false } }
  local back = json.decode(json.encode(value))
  eq(back.name, "x\ny")
  eq(back.list[2], 2.5)
  eq(back.list[3], true)
  eq(back.nested["until"], 1797957200)
  eq(back.nested.paused, false)
  eq(json.encode(back), json.encode(value), "same text again")
end)

test("json.decode: refuses what is not JSON, with a reason, and never raises", function()
  local bad = {
    "", "   ", "{", "}", "[", "[1,]", '{"a":1,}', '{"a" 1}', "{a:1}", "{'a':1}", "01", "1.", ".5", "-", "+1", "1e",
    "tru", "nul", "NaN", "Infinity", '"abc', '"a\\x"', '"\\u12"', '"\\ud83d"', '"\\ude00"', "[1] x", "{} {}", "1 2",
    '"raw\nnewline"', '{"a":1 "b":2}', "[1 2]",
  }
  for _, text in ipairs(bad) do
    local ok, value, err = pcall(json.decode, text)
    eq(ok, true, "raised on [" .. text .. "]")
    eq(value, nil, "accepted [" .. text .. "]")
    assert(type(err) == "string" and err ~= "", "no reason for [" .. text .. "]")
  end
  local _, err = json.decode("[1, ?]")
  assert(err:find("character 5", 1, true), err)
  eq(select(2, json.decode(42)), "not a string")
end)

test("json.decode: every prefix of a document is refused cleanly, never raises", function()
  local doc = '{"brightness":{"paused":false},"power":{"paused":true,"since":1797950000,"until":1797957200,"name":"a\\u00e9\\n"}}'
  eq(select(2, json.decode(doc)), nil, "the whole document is fine")
  for i = 1, #doc - 1 do
    local ok, value, err = pcall(json.decode, doc:sub(1, i))
    eq(ok, true, "raised on prefix " .. i)
    eq(value, nil, "accepted prefix " .. i)
    assert(err, "no reason for prefix " .. i)
  end
end)

test("json.decode: very deep nesting is refused, not a stack overflow", function()
  local text = string.rep("[", 40) .. string.rep("]", 40)
  local ok, value, err = pcall(json.decode, text)
  eq(ok, true)
  eq(value, nil)
  assert(err:find("deeply"), err)
  eq(select(2, json.decode(string.rep("[", 10) .. string.rep("]", 10))), nil, "ten deep is fine")
end)

-- core.state ----------------------------------------------------------------------

local function temp_dir()
  local dir = os.tmpname()
  os.remove(dir)
  os.execute("mkdir -p '" .. dir .. "'")
  return dir
end

test("state: a missing file is not an error", function()
  ops.configure({ state_dir = temp_dir() })
  local state = require("core.state")
  local value, err = state.read("nothing.json")
  eq(value, nil)
  eq(err, nil)
end)

test("state: write then read, and no temporary file is left", function()
  local dir = temp_dir()
  ops.configure({ state_dir = dir })
  local state = require("core.state")
  eq(state.write("x.json", { a = 1, b = { c = "d" } }), true)
  local value = state.read("x.json")
  eq(value.a, 1)
  eq(value.b.c, "d")
  eq(io.open(dir .. "/x.json.tmp"), nil, "temporary file")
  eq(state.write("x.json", { a = 2 }), true)
  eq(state.read("x.json").a, 2, "replaced")
end)

test("state: write makes the directory, and reports failure instead of raising", function()
  local dir = temp_dir() .. "/deeper/still"
  ops.configure({ state_dir = dir })
  local state = require("core.state")
  eq(state.write("x.json", { a = 1 }), true)
  eq(state.read("x.json").a, 1)
  ops.configure({ state_dir = "/proc/nonexistent/dir" })
  eq(state.write("x.json", { a = 1 }), false)
end)

test("state: a broken file is reported with a reason", function()
  local dir = temp_dir()
  ops.configure({ state_dir = dir })
  local state = require("core.state")
  local file = io.open(dir .. "/bad.json", "w")
  file:write('{"a": ')
  file:close()
  local value, err = state.read("bad.json")
  eq(value, nil)
  assert(err and err:find("unexpected end"), tostring(err))
  file = io.open(dir .. "/list.json", "w")
  file:write("[1,2]\n")
  file:close()
  -- a list decodes fine but is not what a state file holds
  value, err = state.read("list.json")
  eq(value, nil)
  eq(err, "expected an object")
  file = io.open(dir .. "/scalar.json", "w")
  file:write("42\n")
  file:close()
  eq(select(2, state.read("scalar.json")), "expected an object")
end)

-- slow operations ---------------------------------------------------------------------

test("ops: an operation that was itself slow says so, with its own path", function()
  local lines = harness("")
  local now = 0
  ops.configure({ clock = function() return now end })
  local slow_child = ops.op("t.child", function() now = now + 30 end)
  local quick_parent = ops.op("t.parent", function() slow_child() now = now + 2 end)
  quick_parent()
  eq(#lines, 1, "one record: the child, not the parent (its time was the child's)")
  local record = json.decode(lines[1])
  eq(record.msg, "slow")
  eq(record.level, "info")
  eq(record.path, "t.parent>t.child")
  eq(record.data.ms, 30)
  eq(record.data.own_ms, 30)
end)

test("ops: quick operations, and a callback well inside the limit, log nothing", function()
  local lines = harness("")
  local now = 0
  ops.configure({ clock = function() return now end })
  local a = ops.op("t.a", function() now = now + 15 end)
  local b = ops.op("t.b", function() now = now + 15 end)
  local root = ops.op("t.root", function() a() b() now = now + 3 end)
  root()
  eq(#lines, 0, "15 ms steps and 33 ms in all: nothing near the limit")
end)

test("ops: a callback near the event limit is reported even when no step is slow", function()
  local lines = harness("")
  local now = 0
  ops.configure({ clock = function() return now end })
  local a = ops.op("t.a", function() now = now + 18 end)
  local b = ops.op("t.b", function() now = now + 18 end)
  local c = ops.op("t.c", function() now = now + 18 end)
  local root = ops.op("t.root", function() a() b() c() end)
  root()
  eq(#lines, 1)
  local record = json.decode(lines[1])
  eq(record.path, "t.root")
  eq(record.data.ms, 54)
  eq(record.data.own_ms, 0)
end)

test("ops: an operation that raises still pops its timing frame", function()
  local lines = harness("")
  ops.configure({ clock = function() return 0 end })
  local bad = ops.op("t.bad", function() error("boom") end)
  local outer = ops.op("t.outer", function() bad() end)
  outer()
  local fine = ops.op("t.fine", function() end)
  fine()
  eq(#lines, 1, "only the error is logged")
end)

test("ops: the real wall clock advances (a kept-open /proc/uptime would not)", function()
  ops.configure({ clock = false })
  local before = ops.wall_ms()
  os.execute("sleep 0.3")
  local after = ops.wall_ms()
  assert(after - before >= 250 and after - before < 2000, string.format("0.3 s sleep measured as %.0f ms", after - before))
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
