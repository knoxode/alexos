--- Named entry points that other programs can call in the running config:
--- Noctalia's hooks, scripts, keybinds. The caller side is `aos hypr ipc call`.
---
--- `hyprctl eval` runs `return <expression>;` and reports only `ok` or the error
--- text, so there is exactly one global, `AosIpc`, and everything else is looked
--- up by name here. An unknown name or a bad argument is a Lua error, which the
--- caller sees as a failure with the message. A handler that itself fails is
--- logged (and notified) by its operation, as any other operation is.

local ops = require("core.ops")
local state = require("core.state")

local M = {}

local NAME_PATTERN = "^[a-z][a-z0-9.-]*$"

local handlers = {}
local order = {}

---@class ipc.Arg
---@field name string
---@field choices? string[]
---@field optional? boolean  may be left out; only trailing arguments can be optional
---@field rest? boolean  the last argument may be given any number of times (zero, if optional)

---@class ipc.Spec
---@field description string
---@field args? ipc.Arg[]  arguments are strings; the ones marked optional come last
---@field validate? fun(...: string): string?  a reason these arguments are wrong, checked before run, so the caller sees it
---@field run fun(...: string)

--- Register an entry point. Registering a name again replaces it, so a config
--- reload never fails on its own earlier registration.
---
---@param name string  lowercase, dots and dashes: "power.source"
---@param spec ipc.Spec
function M.register(name, spec)
  assert(type(name) == "string" and name:match(NAME_PATTERN), "ipc.register: bad name " .. tostring(name))
  assert(type(spec) == "table" and type(spec.run) == "function", "ipc.register: " .. name .. " needs run")
  assert(type(spec.description) == "string", "ipc.register: " .. name .. " needs a description")
  local seen_optional = false
  for _, arg in ipairs(spec.args or {}) do
    assert(not (seen_optional and not arg.optional), "ipc.register: " .. name .. ": a required argument cannot follow an optional one")
    seen_optional = seen_optional or arg.optional
  end
  for i, arg in ipairs(spec.args or {}) do
    assert(not arg.rest or i == #spec.args, "ipc.register: " .. name .. ": only the last argument can repeat")
  end

  local run = ops.op("ipc." .. name, function(...)
    ops.info("called", { args = { ... } })
    return spec.run(...)
  end)

  if not handlers[name] then
    order[#order + 1] = name
  end
  handlers[name] = { spec = spec, run = run }
end

--- Registered names, sorted.
---
---@return string[]
function M.names()
  local names = { table.unpack(order) }
  table.sort(names)
  return names
end

local function contains(list, value)
  for _, item in ipairs(list) do
    if item == value then
      return true
    end
  end
  return false
end

--- Why these arguments are wrong for this entry point, or nil if they are fine.
local function problem(name, spec, args, count)
  local expected = spec.args or {}
  local required = 0
  for _, arg in ipairs(expected) do
    if not arg.optional then
      required = required + 1
    end
  end

  local repeats = #expected > 0 and expected[#expected].rest
  if count < required or (count > #expected and not repeats) then
    local names = {}
    for _, arg in ipairs(expected) do
      local label = arg.optional and ("[" .. arg.name .. "]") or ("<" .. arg.name .. ">")
      names[#names + 1] = arg.rest and (label .. "...") or label
    end
    local takes = repeats and ("at least " .. required) or (required == #expected and tostring(#expected) or (required .. " to " .. #expected))
    return string.format("%s takes %s argument(s) %s, got %d", name, takes, table.concat(names, " "), count)
  end

  for i = 1, count do
    local arg_spec = expected[math.min(i, #expected)]
    if type(args[i]) ~= "string" then
      return string.format("%s: argument %d (%s) must be a string", name, i, arg_spec.name)
    end
    if arg_spec.choices and not contains(arg_spec.choices, args[i]) then
      return string.format("%s: %s must be one of %s, got %q", name, arg_spec.name, table.concat(arg_spec.choices, ", "), args[i])
    end
  end

  if spec.validate then
    local bad = spec.validate(table.unpack(args, 1, count))
    if bad then
      return name .. ": " .. bad
    end
  end

  return nil
end

--- Call an entry point. This is what `AosIpc` is. Raises on an unknown name or
--- bad arguments; returns true once the handler has run.
---
---@param name string
---@param ... string
---@return boolean
function M.call(name, ...)
  local handler = type(name) == "string" and handlers[name] or nil
  if not handler then
    error(string.format("ipc: unknown call %q (known: %s)", tostring(name), table.concat(M.names(), ", ")), 0)
  end

  local count = select("#", ...)
  local bad = problem(name, handler.spec, { ... }, count)
  if bad then
    error("ipc: " .. bad, 0)
  end

  handler.run(...)
  return true
end

--- The registry as plain data: what `aos hypr ipc list` and the completion read.
---
---@return table
function M.registry()
  local out = {}
  for _, name in ipairs(M.names()) do
    local spec = handlers[name].spec
    local args = {}
    for _, arg in ipairs(spec.args or {}) do
      args[#args + 1] = { name = arg.name, choices = arg.choices, optional = arg.optional, rest = arg.rest }
    end
    out[name] = { description = spec.description, args = args }
  end
  return out
end

--- Write the registry to the state directory (core/state replaces the file
--- in one rename). A failure here never breaks the config; the commands just
--- have no list to show.
---
---@param path? string  defaults to <state dir>/ipc.json
---@return boolean written
function M.publish(path)
  return state.write_path(path or state.path("ipc.json"), M.registry())
end

--- Define the one global the caller reaches through `hyprctl eval`.
function M.install()
  _G.AosIpc = M.call
end

--- Forget everything. For tests.
function M.reset()
  handlers = {}
  order = {}
end

return M
