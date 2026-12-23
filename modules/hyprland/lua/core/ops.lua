--- Operations: the one primitive for events, timers and diagnostics.
---
--- An operation is a named function. Wrapping it with op() does three things
--- at once, so a name is never registered in one place and used in another:
---
---   1. registers the name (so ops.names() can list what is filterable),
---   2. catches errors and reports them once, at the outermost operation,
---   3. gives every ops.log() call inside it a path ("monitorChange>assign")
---      to be filtered by.
---
--- Filtering reads the runtime debug file (see core/rules.lua). Walking the
--- operation stack from outermost to innermost, a matching rule sets the
--- level, so enabling an event shows everything beneath it, enabling one
--- function shows only that function, and a deeper rule overrides a shallower
--- one. Errors are always logged.
---
--- Records are JSON Lines in $XDG_STATE_HOME/hypr/alexos.jsonl:
---
---   tail -f ~/.local/state/hypr/alexos.jsonl | jq -c .
---   jq -c 'select(.op | startswith("workspaces"))' ~/.local/state/hypr/alexos.jsonl

local json = require("core.json")
local rules = require("core.rules")

local M = {}

local LEVELS = rules.LEVELS
local LEVEL_NAMES = { "error", "warn", "info", "debug", "trace" }

local FIELD_ORDER = { "ts", "level", "path", "msg" }

-- Injectable environment, so the module runs in plain Lua for tests.
local env = {}

local function state_dir()
  if env.state_dir then
    return env.state_dir
  end
  local base = os.getenv("XDG_STATE_HOME")
  if not base or base == "" then
    base = (os.getenv("HOME") or ".") .. "/.local/state"
  end
  return base .. "/hypr"
end

local function default_read_rules()
  local file = io.open(state_dir() .. "/debug", "r")
  if not file then
    return ""
  end
  local text = file:read("a")
  file:close()
  return text
end

-- nil = not tried yet; false = unavailable, don't retry.
local log_file = nil
local log_day = nil -- the day the open log file is being written for

local function today()
  if env.today then
    return env.today()
  end
  return os.date("%Y-%m-%d")
end

local function exists(path)
  local file = io.open(path, "r")
  if file then
    file:close()
    return true
  end
  return false
end

--- The day (YYYY-MM-DD) of the first record in a log file, or nil.
local function first_day(path)
  local file = io.open(path, "r")
  if not file then
    return nil
  end
  local line = file:read("l")
  file:close()
  return line and line:match('"ts":"(%d%d%d%d%-%d%d%-%d%d)') or nil
end

--- If the live log holds an earlier day's records, rename it to
--- alexos-<day>.jsonl so a new day starts a new file. A rename is cheap and
--- spawns nothing, so it is safe inside the compositor; deleting old files is
--- done outside it, by a timer (see modules/hyprland/default.nix).
local function rotate_stale(dir)
  local live = dir .. "/alexos.jsonl"
  local day = first_day(live)
  if not day or day == today() then
    return
  end

  local target = dir .. "/alexos-" .. day .. ".jsonl"
  local n = 0
  while exists(target) do
    n = n + 1
    target = dir .. "/alexos-" .. day .. "-" .. n .. ".jsonl"
  end
  os.rename(live, target)
end

local function default_sink(line)
  local dir = state_dir()
  local day = today()

  -- Midnight passed while running: close, so the file is rotated below.
  if log_file and log_day ~= day then
    log_file:close()
    log_file = nil
  end

  if log_file == nil then
    rotate_stale(dir)
    log_file = io.open(dir .. "/alexos.jsonl", "a")
    if not log_file then
      os.execute("mkdir -p '" .. dir .. "'")
      log_file = io.open(dir .. "/alexos.jsonl", "a") or false
    end
    log_day = day
  end

  if log_file then
    log_file:write(line, "\n")
    log_file:flush()
  end
end

local function default_notify(text)
  pcall(function()
    hl.notification.create({ text = text, timeout = 8000, icon = "warn" })
  end)
end

local function default_now()
  return os.date("%Y-%m-%dT%H:%M:%S")
end

local function get(name)
  local override = env[name]
  if override ~= nil then
    return override
  end
  return ({
    read_rules = default_read_rules,
    sink = default_sink,
    notify = default_notify,
    now = default_now,
  })[name]
end

-- Operation state.
local stack = {} -- names of the operations currently running, outermost first
local frames = {} -- one per running operation: how long its children took, for self time
local registered = {} -- name -> true
local op_names = setmetatable({}, { __mode = "k" }) -- wrapped fn -> name
local cached_text = nil
local cached_rules = {}

--- The directory the log, the debug file and the IPC registry live in.
---
---@return string
function M.state_dir()
  return state_dir()
end

--- Override the environment (tests, or a different log location).
---
---@param overrides { read_rules?: fun():string, sink?: fun(line: string), notify?: fun(text: string), now?: fun():string, today?: fun():string, state_dir?: string, hl?: table }
function M.configure(overrides)
  for key, value in pairs(overrides or {}) do
    env[key] = value
  end
end

--- Forget all state, including overrides. For tests.
function M.reset()
  if log_file then
    log_file:close()
  end
  log_file = nil
  log_day = nil
  env = {}
  stack = {}
  registered = {}
  op_names = setmetatable({}, { __mode = "k" })
  frames = {}
  cached_text = nil
  cached_rules = {}
end

local function current_path()
  return table.concat(stack, ">")
end

local function threshold()
  local level = rules.DEFAULT
  for _, name in ipairs(stack) do
    local matched = rules.level_for(cached_rules, name)
    if matched ~= nil then
      level = matched
    end
  end
  return level
end

---@param level integer
---@param msg string
---@param data? table
local function emit(level, msg, data)
  local record = {
    ts = get("now")(),
    level = LEVEL_NAMES[level],
    op = stack[#stack] or "-",
    path = current_path(),
    msg = msg,
    data = data,
  }
  get("sink")(json.encode(record, FIELD_ORDER))
end

--- Log a record if the current operation's filter allows this level.
--- Outside any operation the default level applies.
---
---@param level_name "error"|"warn"|"info"|"debug"|"trace"
---@param msg string
---@param data? table  structured fields, kept nested under `data`
function M.log(level_name, msg, data)
  local level = LEVELS[level_name]
  assert(level and level > 0, "unknown log level: " .. tostring(level_name))

  if level == LEVELS.error or level <= threshold() then
    emit(level, msg, data)
  end
end

for _, level_name in ipairs(LEVEL_NAMES) do
  M[level_name] = function(msg, data)
    M.log(level_name, msg, data)
  end
end

--- Show the user a short notice (a desktop notification where there is one).
---
---@param text string
function M.notify(text)
  get("notify")(text)
end

--- Re-read the debug file when it changed. Called at each outermost operation,
--- so editing the file takes effect on the next event with no reload.
local function refresh_rules()
  local text = get("read_rules")() or ""
  if text == cached_text then
    return
  end

  cached_text = text
  local parsed, problems = rules.parse(text)
  cached_rules = parsed

  for _, problem in ipairs(problems) do
    emit(LEVELS.warn, "debug file: " .. problem)
  end
end

-- Errors cross nested operations as this table, so the outermost operation
-- logs once and with the path of the operation that actually failed.
local function capture(err)
  if type(err) == "table" and err.ops_error then
    return err
  end
  return {
    ops_error = true,
    message = tostring(err),
    trace = debug.traceback("", 2),
    path = current_path(),
    op = stack[#stack],
  }
end

-- Hyprland allows a Lua callback very little wall-clock time (50 ms for an
-- event or a timer, 250 ms for `hyprctl eval`) and only notices an overrun when
-- Lua next runs, so the line in its error names where Lua happened to be, not
-- what was slow. Operations measure themselves, so the log can say.
local SLOW_SELF_MS = 20 -- an operation that spent this long itself (not in its children)
local SLOW_ROOT_MS = 40 -- a whole callback this long is close to the 50 ms event limit

--- Wall-clock milliseconds from a monotonic source. Lua has only CPU time
--- (os.clock) and whole seconds (os.time); /proc/uptime has hundredths.
---
--- The file is opened afresh on every call. Keeping it open and seeking back to
--- the start looks cheaper, but libc then answers from its buffer, so the value
--- does not advance until the buffer happens to refill: readings stand still and
--- then jump. A read of a procfs file is three cheap system calls.
---
---@return number
local function wall_ms()
  if env.clock then
    return env.clock()
  end
  local file = io.open("/proc/uptime", "r")
  if file then
    local seconds = file:read("n")
    file:close()
    if seconds then
      return seconds * 1000
    end
  end
  return os.clock() * 1000
end

--- The same clock, for tests that want the real one.
M.wall_ms = wall_ms

--- Define an operation.
---
--- Call the result like the original function. Error behaviour: inside
--- another operation it propagates to the outermost one, which logs it
--- (with the path of the failing operation), shows one notification, and
--- returns nothing instead of raising into Hyprland.
---
---@generic F: function
---@param name string  unique, dotted: "workspaces.plan"
---@param fn F
---@return F
function M.op(name, fn)
  assert(type(name) == "string" and name ~= "", "operation needs a name")
  assert(type(fn) == "function", "operation needs a function: " .. name)

  registered[name] = true

  local wrapped = function(...)
    local root = #stack == 0
    if root then
      refresh_rules()
    end

    stack[#stack + 1] = name
    local frame = { children = 0 }
    frames[#frames + 1] = frame
    local started = wall_ms()
    local results = table.pack(xpcall(fn, capture, ...))
    local took = wall_ms() - started
    frames[#frames] = nil
    if frames[#frames] then
      frames[#frames].children = frames[#frames].children + took
    end

    -- Say so when this operation, not something it called, was the slow part
    -- (while its name is still on the stack, so the record carries its path).
    local own = took - frame.children
    if own >= SLOW_SELF_MS or (root and took >= SLOW_ROOT_MS) then
      emit(LEVELS.info, "slow", { ms = math.floor(took), own_ms = math.floor(own) })
    end
    stack[#stack] = nil

    if results[1] then
      return table.unpack(results, 2, results.n)
    end

    local err = results[2]
    if not root then
      error(err, 0)
    end

    -- Root: log with the failing operation's own path.
    local saved = stack
    stack = {}
    for part in (err.path or name):gmatch("[^>]+") do
      stack[#stack + 1] = part
    end
    emit(LEVELS.error, err.message, { trace = err.trace })
    stack = saved

    get("notify")((err.op or name) .. " failed, see alexos.jsonl")
  end

  op_names[wrapped] = name
  return wrapped
end

--- Behaviour switches the debug file sets for the operation running now.
--- Walking the stack outermost to innermost, a matching rule overrides what
--- an outer one said, like levels do.
---
---@return { dryrun: boolean, skip: table<string, boolean> }
function M.modifiers()
  local dryrun, skip = false, {}
  for _, name in ipairs(stack) do
    local d, s = rules.modifiers_for(cached_rules, name)
    if d ~= nil then
      dryrun = d
    end
    if s then
      skip = s
    end
  end
  return { dryrun = dryrun, skip = skip }
end

--- All registered operation names, sorted: what the debug file can select.
---
---@return string[]
function M.names()
  local names = {}
  for name in pairs(registered) do
    names[#names + 1] = name
  end
  table.sort(names)
  return names
end

local function host()
  return env.hl or hl
end

local function require_op(fn, what)
  assert(op_names[fn], what .. " needs an operation made with ops.op()")
end

--- Run an operation on a Hyprland event. The event's arguments are passed on.
---
---@param event string
---@param fn function  an operation
function M.on(event, fn)
  require_op(fn, "ops.on")
  host().on(event, function(...)
    return fn(...)
  end)
end

--- Run an operation once after a delay. Extra arguments are passed to it,
--- so a timer can carry what the event knew (the removed monitor's name).
---
---@param ms integer
---@param fn function  an operation
---@param ... any
function M.after(ms, fn, ...)
  require_op(fn, "ops.after")
  local args = table.pack(...)
  return host().timer(function()
    fn(table.unpack(args, 1, args.n))
  end, { timeout = ms, type = "oneshot" })
end

--- Run an operation repeatedly.
---
---@param ms integer
---@param fn function  an operation
function M.every(ms, fn)
  require_op(fn, "ops.every")
  return host().timer(function()
    fn()
  end, { timeout = ms, type = "repeat" })
end

return M
