--- Display: the commands that change the saved monitor arrangements. Pure.
---
--- `aos hypr monitor set|save|reset` end up here, through the IPC entry points
--- in events. They take port names (DP-1), which is what a person types and
--- what an IPC argument can carry; the saved data uses descriptions, which
--- stay the same when ports swap. This is the translation, plus the wording of
--- what went wrong.
---
--- Every function returns the new database, or nil and a problem:
---   { kind = "invalid"|"conflict", message = "...", options? = { "replace", "insert" } }
--- A conflict message starts with "conflict:" and names the resolve= options, so
--- a command line can offer them.

local layouts = require("lib.layouts")
local plan = require("systems.display.plan")

local M = {}

local OPTIONS = { position = true, mode = true, scale = true, rank = true, resolve = true }

local function invalid(message)
  return nil, { kind = "invalid", message = message }
end

---@param ctx ctx.Context
---@return table<string, ctx.Monitor> by_name
---@return string[] names
local function index(ctx)
  local by_name, names = {}, {}
  for _, monitor in ipairs(ctx.monitors) do
    by_name[monitor.name] = monitor
    names[#names + 1] = monitor.name
  end
  return by_name, names
end

---@param ctx ctx.Context
---@return string[]
local function descriptions(ctx)
  local out = {}
  for _, monitor in ipairs(ctx.monitors) do
    out[#out + 1] = monitor.description
  end
  return out
end

--- "key=value" words into a table. A key twice, or one not known, is refused.
---
---@param words string[]
---@return table<string, string>? options
---@return string? err
local function parse_options(words)
  local options = {}
  for _, word in ipairs(words) do
    local key, value = word:match("^([a-z]+)=(.+)$")
    if not key or not OPTIONS[key] then
      return nil, string.format("%q is not an option (use position=, mode=, scale=, rank=, resolve=)", word)
    end
    if options[key] then
      return nil, key .. " is given twice"
    end
    options[key] = value
  end
  if next(options) == nil then
    return nil, "nothing to set (use position=, mode=, scale= or rank=)"
  end
  if options.resolve and not options.position then
    return nil, "resolve= only means something with position="
  end
  return options, nil
end

--- A position as typed (ports: "right-of:eDP-1") into what is saved
--- (descriptions: "right-of:BOE ...").
local function to_saved_position(text, by_name)
  local parsed, err = layouts.parse_position(text)
  if not parsed then
    return nil, err
  end
  if parsed.kind == "side" then
    local ref = by_name[parsed.ref]
    if not ref then
      return nil, string.format("no monitor named %s is connected", parsed.ref)
    end
    return parsed.side .. ":" .. ref.description
  end
  return text
end

--- The saved position as a person reads it (ports), for messages.
local function show(position, ctx)
  local parsed = layouts.parse_position(position)
  if parsed and parsed.kind == "side" then
    for _, monitor in ipairs(ctx.monitors) do
      if monitor.description == parsed.ref then
        return parsed.side .. ":" .. monitor.name
      end
    end
  end
  return position
end

---@param ctx ctx.Context
---@param desc string
---@return string
local function name_of(ctx, desc)
  for _, monitor in ipairs(ctx.monitors) do
    if monitor.description == desc then
      return monitor.name
    end
  end
  return desc
end

--- Set a monitor's saved preferences: its mode and scale (true of the screen)
--- and its position and rank (true of this combination of monitors).
---
---@param ctx ctx.Context
---@param db layouts.Db
---@param name string  the port, as in DP-1
---@param words string[]  position=..., mode=..., scale=..., rank=..., resolve=...
---@return layouts.Db? db
---@return table? problem
---@return string? note  what was done, for the log
function M.set(ctx, db, name, words)
  local by_name, names = index(ctx)
  local monitor = by_name[name]
  if not monitor then
    return invalid(string.format("no monitor named %s is connected (connected: %s)", name, table.concat(names, ", ")))
  end
  local descs = descriptions(ctx)
  if layouts.ambiguous(descs) then
    return invalid("these monitors cannot be told apart by description, so nothing can be saved for them")
  end

  local options, err = parse_options(words)
  if not options then
    return invalid(err)
  end

  local out = db
  local done = {}

  if options.mode then
    if options.mode == "auto" then
      out = layouts.set_device(out, monitor.description, "mode", nil)
    else
      if not layouts.parse_mode(options.mode) then
        return invalid("mode must look like 2560x1440@60, or auto")
      end
      if not plan.saved_mode(monitor, options.mode) then
        return invalid(string.format("%s does not offer %s", name, options.mode))
      end
      out = layouts.set_device(out, monitor.description, "mode", options.mode)
    end
    done[#done + 1] = "mode=" .. options.mode
  end

  if options.scale then
    if options.scale == "auto" then
      out = layouts.set_device(out, monitor.description, "scale", nil)
    else
      local scale = tonumber(options.scale)
      if not scale or scale <= 0 or scale > 10 then
        return invalid("scale must be a number above 0 and up to 10, or auto")
      end
      out = layouts.set_device(out, monitor.description, "scale", scale)
    end
    done[#done + 1] = "scale=" .. options.scale
  end

  if options.rank then
    local rank = tonumber(options.rank)
    if not rank or rank < 1 or rank % 1 ~= 0 then
      return invalid("rank must be a whole number from 1")
    end
    out = layouts.set_rank(out, descs, monitor.description, rank)
    done[#done + 1] = "rank=" .. options.rank
  end

  if options.position then
    local saved, perr = to_saved_position(options.position, by_name)
    if not saved then
      return invalid(perr)
    end

    -- sizes come from the mode and scale as they will be after this edit
    local choices = plan.choose({
      monitors = ctx.monitors,
      on_AC = ctx.on_AC,
      layouts = out,
    })
    local result, problem = layouts.set_position(out, plan.items(choices), monitor.description, saved, options.resolve)
    if not result then
      if problem.kind == "conflict" then
        local other = name_of(ctx, problem.other)
        local lines = { string.format("conflict: %s already sits there, and %s wants it (%s)", other, name, options.position) }
        for _, option in ipairs(problem.options or {}) do
          if option == "replace" then
            lines[#lines + 1] = string.format("resolve=replace: %s takes it; %s moves to the far right", name, other)
          elseif option == "insert" then
            local side = layouts.parse_position(saved).side
            lines[#lines + 1] = string.format("resolve=insert: %s takes it; %s moves beside it (%s:%s)", name, other, side, name)
          end
        end
        lines[#lines + 1] = "or choose another place"
        return nil, { kind = "conflict", message = table.concat(lines, "\n"), options = problem.options, subject = name, other = other }
      end
      return invalid(problem.message)
    end
    out = result
    done[#done + 1] = "position=" .. options.position .. (options.resolve and (" resolve=" .. options.resolve) or "")
  end

  return out, nil, string.format("%s: %s", name, table.concat(done, " "))
end

--- Save the layout as it is now as the setup for this combination of monitors.
--- A monitor exactly beside another is saved relative to it.
---
---@param ctx ctx.Context
---@param db layouts.Db
---@return layouts.Db? db
---@return table? problem
---@return string? note
function M.save(ctx, db)
  if #ctx.monitors == 0 then
    return invalid("no monitors are connected")
  end
  if layouts.ambiguous(descriptions(ctx)) then
    return invalid("these monitors cannot be told apart by description, so nothing can be saved for them")
  end

  local live = {}
  for _, monitor in ipairs(ctx.monitors) do
    if not (monitor.x and monitor.y and monitor.width and monitor.height) then
      return invalid(name_of(ctx, monitor.description) .. " has no known position yet: try again in a moment")
    end
    local factor = monitor.scale or 1
    live[#live + 1] = {
      desc = monitor.description,
      x = monitor.x,
      y = monitor.y,
      w = math.floor(monitor.width / factor + 0.5),
      h = math.floor(monitor.height / factor + 0.5),
    }
  end

  local saved = layouts.snapshot(db, live)
  local setup = layouts.find_setup(saved, descriptions(ctx))
  local parts = {}
  for _, monitor in ipairs(ctx.monitors) do
    parts[#parts + 1] = monitor.name .. " " .. show(setup.layout[monitor.description].position, ctx)
  end
  return saved, nil, "saved: " .. table.concat(parts, ", ")
end

--- Forget saved things. `what` is "setup" (the arrangement saved for exactly
--- the monitors connected now) or a port name (that monitor's saved mode and
--- scale).
---
---@param ctx ctx.Context
---@param db layouts.Db
---@param what string
---@return layouts.Db? db
---@return table? problem
---@return string? note
function M.reset(ctx, db, what)
  if what == "setup" then
    local out, removed = layouts.forget_setup(db, descriptions(ctx))
    if not removed then
      return invalid("nothing is saved for exactly these monitors")
    end
    return out, nil, "forgot the setup for the connected monitors"
  end

  local by_name, names = index(ctx)
  local monitor = by_name[what]
  if not monitor then
    return invalid(string.format("reset takes setup or a monitor name (connected: %s)", table.concat(names, ", ")))
  end
  if not db.monitors[monitor.description] then
    return invalid(what .. " has no saved mode or scale")
  end
  local out = layouts.copy(db)
  out.monitors[monitor.description] = nil
  return out, nil, "forgot the saved mode and scale of " .. what
end

return M
