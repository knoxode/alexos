--- Saved monitor arrangements. Pure functions: no Hyprland, no files.
---
--- Two kinds of preference, kept apart on purpose:
---
---   per monitor (db.monitors[description]):  what is true of that screen
---       { mode = "2560x1440@60", scale = 1.25 }
---   per setup (db.setups[]):                 what is true of one combination
---       { members = { desc, desc }, primary = desc,
---         layout = { [desc] = { position = "right-of:<desc>", rank = 2 } } }
---
--- A setup is the set of monitors connected together. Positions and ranks only
--- mean something among monitors that are plugged in at the same time, so two
--- saved setups can claim the same slot without either being wrong. A conflict
--- can only exist inside one setup, and it is caught when that setup is edited.
---
--- Positions are "right-of:<desc>", "left-of:", "above:", "below:" (the edges
--- touch, tops or left sides aligned) or absolute "X,Y". Monitors are known by
--- their description, not their port (DP-1 and DP-2 can swap); one that reports
--- no description (a virtual output) by "port:NAME", the only name it has.

local M = {}

M.SIDES = { "right-of", "left-of", "above", "below" }

--- Two refresh rates are the same mode within this (Hyprland reports 143.99899
--- where the mode list says 143.999).
M.REFRESH_TOLERANCE = 0.5

---@class layouts.Setup
---@field members string[]  descriptions, sorted
---@field primary? string
---@field layout table<string, { position?: string, rank?: integer }>

---@class layouts.Db
---@field monitors table<string, { mode?: string, scale?: number }>
---@field setups layouts.Setup[]

---@return layouts.Db
function M.empty()
  return { monitors = {}, setups = {} }
end

local function copy(value)
  if type(value) ~= "table" then
    return value
  end
  local out = {}
  for k, v in pairs(value) do
    out[k] = copy(v)
  end
  return out
end

M.copy = copy

-- parsing ---------------------------------------------------------------------------

--- "2560x1440@60" -> 2560, 1440, 60. The refresh rate may be left out.
---
---@param text string
---@return integer? width
---@return integer? height
---@return number? refresh
function M.parse_mode(text)
  if type(text) ~= "string" then
    return nil
  end
  local w, h, r = text:match("^(%d+)x(%d+)@([%d%.]+)$")
  if not w then
    w, h = text:match("^(%d+)x(%d+)$")
  end
  if not w then
    return nil
  end
  local refresh = r and tonumber(r) or nil
  if r and not refresh then
    return nil
  end
  return tonumber(w), tonumber(h), refresh
end

---@class layouts.Position
---@field kind "side"|"absolute"|"auto"
---@field side? string
---@field ref? string
---@field x? integer
---@field y? integer

--- "right-of:Dell", "10,20", or "auto".
---
---@param text string
---@return layouts.Position? position
---@return string? err
function M.parse_position(text)
  if type(text) ~= "string" or text == "" then
    return nil, "a position must be text"
  end
  if text == "auto" then
    return { kind = "auto" }
  end
  local x, y = text:match("^(-?%d+),(-?%d+)$")
  if x then
    return { kind = "absolute", x = tonumber(x), y = tonumber(y) }
  end
  for _, side in ipairs(M.SIDES) do
    if text:sub(1, #side + 1) == side .. ":" then
      local ref = text:sub(#side + 2)
      if ref == "" then
        return nil, side .. " needs a monitor: " .. side .. ":NAME"
      end
      return { kind = "side", side = side, ref = ref }
    end
  end
  return nil, string.format("position must be right-of:NAME, left-of:NAME, above:NAME, below:NAME, X,Y or auto, got %q", text)
end

-- the saved data ----------------------------------------------------------------------

local function is_member(setup, desc)
  for _, member in ipairs(setup.members) do
    if member == desc then
      return true
    end
  end
  return false
end

--- Check decoded JSON and return it as a database. Strict: anything wrong
--- refuses the whole file, with the reason, so a half-understood file is never
--- acted on.
---
---@param data any
---@return layouts.Db? db
---@return string? err
function M.check(data)
  if type(data) ~= "table" then
    return nil, "not an object"
  end
  local db = M.empty()

  if data.monitors ~= nil then
    if type(data.monitors) ~= "table" then
      return nil, "monitors must be an object"
    end
    for desc, device in pairs(data.monitors) do
      if type(device) ~= "table" then
        return nil, "monitors[" .. desc .. "] must be an object"
      end
      if device.mode ~= nil and not M.parse_mode(device.mode) then
        return nil, "monitors[" .. desc .. "].mode must look like 2560x1440@60"
      end
      if device.scale ~= nil and (type(device.scale) ~= "number" or device.scale <= 0) then
        return nil, "monitors[" .. desc .. "].scale must be a number above zero"
      end
      db.monitors[desc] = { mode = device.mode, scale = device.scale }
    end
  end

  if data.setups ~= nil then
    if type(data.setups) ~= "table" then
      return nil, "setups must be a list"
    end
    for i, saved in ipairs(data.setups) do
      local where = "setups[" .. i .. "]"
      if type(saved) ~= "table" or type(saved.members) ~= "table" or #saved.members == 0 then
        return nil, where .. ".members must be a list of descriptions"
      end
      local setup = { members = {}, layout = {} }
      local seen = {}
      for _, desc in ipairs(saved.members) do
        if type(desc) ~= "string" or desc == "" or seen[desc] then
          return nil, where .. ".members must be distinct, non-empty text"
        end
        seen[desc] = true
        setup.members[#setup.members + 1] = desc
      end
      table.sort(setup.members)

      if saved.primary ~= nil then
        if not seen[saved.primary] then
          return nil, where .. ".primary is not one of the members"
        end
        setup.primary = saved.primary
      end

      for desc, entry in pairs(saved.layout or {}) do
        if not seen[desc] then
          return nil, where .. ".layout has " .. tostring(desc) .. ", which is not a member"
        end
        if type(entry) ~= "table" then
          return nil, where .. ".layout[" .. desc .. "] must be an object"
        end
        local out = {}
        if entry.position ~= nil then
          local position, err = M.parse_position(entry.position)
          if not position then
            return nil, where .. ".layout[" .. desc .. "]: " .. err
          end
          if position.kind == "side" and not seen[position.ref] then
            return nil, where .. ".layout[" .. desc .. "] refers to " .. position.ref .. ", which is not a member"
          end
          out.position = entry.position
        end
        if entry.rank ~= nil then
          if type(entry.rank) ~= "number" or entry.rank < 1 or entry.rank % 1 ~= 0 then
            return nil, where .. ".layout[" .. desc .. "].rank must be a whole number from 1"
          end
          out.rank = entry.rank
        end
        setup.layout[desc] = out
      end

      db.setups[#db.setups + 1] = setup
    end
  end

  return db, nil
end

-- finding the setup for what is connected ------------------------------------------------------

--- Whether two lists hold the same descriptions.
local function same_set(a, b)
  if #a ~= #b then
    return false
  end
  local in_a = {}
  for _, v in ipairs(a) do
    in_a[v] = true
  end
  for _, v in ipairs(b) do
    if not in_a[v] then
      return false
    end
  end
  return true
end

--- Descriptions that cannot tell their monitors apart (two identical screens
--- with no serial, or a monitor reporting none). A setup cannot name them, so
--- layouts are left out when this is true.
---
---@param connected string[]
---@return boolean
function M.ambiguous(connected)
  local seen = {}
  for _, desc in ipairs(connected) do
    if desc == "" or seen[desc] then
      return true
    end
    seen[desc] = true
  end
  return false
end

--- The setup to use for what is connected: the one for exactly this
--- combination, else the largest saved one whose monitors are all connected
--- (the rest are placed automatically).
---
---@param db layouts.Db
---@param connected string[]  descriptions
---@return layouts.Setup? setup
---@return "exact"|"base"|nil how
function M.find_setup(db, connected)
  local here = {}
  for _, desc in ipairs(connected) do
    here[desc] = true
  end

  local best
  for _, setup in ipairs(db.setups) do
    if same_set(setup.members, connected) then
      return setup, "exact"
    end
    local inside = true
    for _, member in ipairs(setup.members) do
      if not here[member] then
        inside = false
        break
      end
    end
    if inside and (not best or #setup.members > #best.members) then
      best = setup
    end
  end

  if best then
    return best, "base"
  end
  return nil, nil
end

-- arranging --------------------------------------------------------------------------------

---@class layouts.Item
---@field desc string
---@field name string  the port, for messages
---@field w integer    logical width (pixels / scale)
---@field h integer

---@class layouts.Rect
---@field x integer
---@field y integer
---@field w integer
---@field h integer

---@class layouts.Problem
---@field kind "overlap"|"dangling"|"cycle"
---@field desc string
---@field other? string

--- Where each monitor goes. Monitors the layout does not place (new in this
--- combination, or "auto") go to the right of everything placed so far, tops at
--- zero, in the order given. A reference to a monitor that is not there, or a
--- cycle, is a problem and falls back to the same automatic placement. The
--- result is shifted so the top-left is 0,0.
---
---@param items layouts.Item[]
---@param layout table<string, { position?: string }>
---@return table<string, layouts.Rect> placed
---@return layouts.Problem[] problems
function M.arrange(items, layout)
  local problems = {}
  local placed = {}
  local by_desc = {}
  for _, item in ipairs(items) do
    by_desc[item.desc] = item
  end

  -- what each monitor asked for
  local wants = {}
  for _, item in ipairs(items) do
    local entry = layout[item.desc]
    local position = entry and entry.position and M.parse_position(entry.position) or { kind = "auto" }
    wants[item.desc] = position
  end

  local function put(item, x, y)
    placed[item.desc] = { x = x, y = y, w = item.w, h = item.h }
  end

  local function right_edge()
    local edge
    for _, rect in pairs(placed) do
      if not edge or rect.x + rect.w > edge then
        edge = rect.x + rect.w
      end
    end
    return edge or 0
  end

  for _, item in ipairs(items) do
    local want = wants[item.desc]
    if want.kind == "absolute" then
      put(item, want.x, want.y)
    end
  end

  local function relative(item, want)
    local ref = placed[by_desc[want.ref] and want.ref or ""]
    if not ref then
      return false
    end
    if want.side == "right-of" then
      put(item, ref.x + ref.w, ref.y)
    elseif want.side == "left-of" then
      put(item, ref.x - item.w, ref.y)
    elseif want.side == "above" then
      put(item, ref.x, ref.y - item.h)
    else
      put(item, ref.x, ref.y + ref.h)
    end
    return true
  end

  while true do
    local progress = false
    for _, item in ipairs(items) do
      local want = wants[item.desc]
      if not placed[item.desc] and want.kind == "side" and relative(item, want) then
        progress = true
      end
    end
    if not progress then
      -- Nothing left can be placed from what is down. Put the first monitor
      -- with no position down automatically; it may be what others point at.
      for _, item in ipairs(items) do
        if not placed[item.desc] and wants[item.desc].kind == "auto" then
          put(item, right_edge(), 0)
          progress = true
          break
        end
      end
    end
    if not progress then
      break
    end
  end

  -- What is left refers to something that is not there, or to each other.
  for _, item in ipairs(items) do
    if not placed[item.desc] then
      local want = wants[item.desc]
      local missing = not by_desc[want.ref]
      problems[#problems + 1] = { kind = missing and "dangling" or "cycle", desc = item.desc, other = want.ref }
      put(item, right_edge(), 0)
    end
  end

  -- top-left at 0,0
  local min_x, min_y
  for _, rect in pairs(placed) do
    min_x = min_x and math.min(min_x, rect.x) or rect.x
    min_y = min_y and math.min(min_y, rect.y) or rect.y
  end
  for _, rect in pairs(placed) do
    rect.x = rect.x - (min_x or 0)
    rect.y = rect.y - (min_y or 0)
  end

  for i, a in ipairs(items) do
    for j = i + 1, #items do
      local b = items[j]
      local ra, rb = placed[a.desc], placed[b.desc]
      if ra.x < rb.x + rb.w and rb.x < ra.x + ra.w and ra.y < rb.y + rb.h and rb.y < ra.y + ra.h then
        problems[#problems + 1] = { kind = "overlap", desc = a.desc, other = b.desc }
      end
    end
  end

  return placed, problems
end

-- editing ----------------------------------------------------------------------------------------

local function sorted(list)
  local out = { table.unpack(list) }
  table.sort(out)
  return out
end

--- The setup for exactly these monitors, made if there is none: a copy of the
--- base one (restricted to what is connected) so the monitors already
--- arranged stay as they were.
---
---@param db layouts.Db  changed in place; pass a copy
---@param connected string[]
---@return layouts.Setup
local function setup_for_edit(db, connected)
  local setup, how = M.find_setup(db, connected)
  if setup and how == "exact" then
    return setup
  end
  local fresh = { members = sorted(connected), layout = {} }
  if setup then
    fresh.primary = setup.primary
    fresh.layout = copy(setup.layout)
  end
  db.setups[#db.setups + 1] = fresh
  return fresh
end

M.setup_for_edit = setup_for_edit

--- Set one monitor's position in the setup for the connected combination.
---
--- If the new place is taken, nothing is changed and the conflict comes back,
--- so the caller can ask. `resolve` then settles it:
---   "replace"  the new one takes the place, the one that was there moves to
---              the far right (automatic placement)
---   "insert"   the new one takes the place and the one that was there is
---              placed beside it, on the same side of it
---
---@param db layouts.Db  not changed
---@param items layouts.Item[]  the connected monitors, with their sizes
---@param subject string  description
---@param position string  "right-of:<desc>", "X,Y", "auto"
---@param resolve? "replace"|"insert"
---@return layouts.Db? db  the new database
---@return { kind: "conflict"|"invalid", message: string, subject?: string, other?: string, options?: string[] }? problem
function M.set_position(db, items, subject, position, resolve)
  local parsed, err = M.parse_position(position)
  if not parsed then
    return nil, { kind = "invalid", message = err }
  end
  local present = {}
  local connected = {}
  for _, item in ipairs(items) do
    present[item.desc] = item
    connected[#connected + 1] = item.desc
  end
  if not present[subject] then
    return nil, { kind = "invalid", message = "that monitor is not connected" }
  end
  if parsed.kind == "side" then
    if parsed.ref == subject then
      return nil, { kind = "invalid", message = "a monitor cannot be placed relative to itself" }
    end
    if not present[parsed.ref] then
      return nil, { kind = "invalid", message = "the monitor it is placed against is not connected" }
    end
  end

  local out = copy(db)
  local setup = setup_for_edit(out, connected)
  setup.layout[subject] = setup.layout[subject] or {}
  setup.layout[subject].position = parsed.kind ~= "auto" and position or nil

  local placed, problems = M.arrange(items, setup.layout)
  local clash
  for _, problem in ipairs(problems) do
    if problem.kind ~= "overlap" then
      return nil, { kind = "invalid", message = problem.kind .. " in the arrangement: " .. problem.desc }
    end
    if problem.desc == subject or problem.other == subject then
      clash = problem
    end
  end
  if not clash then
    if #problems > 0 then
      return nil, { kind = "conflict", message = "the arrangement would overlap", subject = subject, other = problems[1].other, options = { "replace" } }
    end
    return out, nil
  end

  local other = clash.desc == subject and clash.other or clash.desc
  local options = { "replace" }
  local other_entry = setup.layout[other] or {}
  local other_pos = other_entry.position and M.parse_position(other_entry.position)
  if parsed.kind == "side" and other_pos and other_pos.kind == "side" and other_pos.side == parsed.side and other_pos.ref == parsed.ref then
    options[#options + 1] = "insert"
  end

  if not resolve then
    return nil, { kind = "conflict", message = "that place is taken", subject = subject, other = other, options = options }
  end

  if resolve == "replace" then
    setup.layout[other] = setup.layout[other] or {}
    setup.layout[other].position = nil
  elseif resolve == "insert" then
    if not options[2] then
      return nil, { kind = "invalid", message = "insert needs the other monitor to sit on the same side of the same monitor" }
    end
    setup.layout[other].position = parsed.side .. ":" .. subject
  else
    return nil, { kind = "invalid", message = "resolve must be replace or insert" }
  end

  placed, problems = M.arrange(items, setup.layout)
  if #problems > 0 then
    return nil, { kind = "conflict", message = "still overlapping after that: choose another place", subject = subject, other = problems[1].other, options = {} }
  end
  return out, nil
end

--- Set what is true of one monitor (mode, scale). nil clears it.
---
---@param db layouts.Db
---@param desc string
---@param field "mode"|"scale"
---@param value string|number|nil
---@return layouts.Db
function M.set_device(db, desc, field, value)
  local out = copy(db)
  out.monitors[desc] = out.monitors[desc] or {}
  out.monitors[desc][field] = value
  if next(out.monitors[desc]) == nil then
    out.monitors[desc] = nil
  end
  return out
end

--- Set one monitor's rank in the setup for the connected combination.
---
---@param db layouts.Db
---@param connected string[]
---@param desc string
---@param rank integer|nil
---@return layouts.Db
function M.set_rank(db, connected, desc, rank)
  local out = copy(db)
  local setup = setup_for_edit(out, connected)
  setup.layout[desc] = setup.layout[desc] or {}
  setup.layout[desc].rank = rank
  return out
end

--- Forget the setup saved for exactly these monitors.
---
---@param db layouts.Db
---@param connected string[]
---@return layouts.Db db
---@return boolean removed
function M.forget_setup(db, connected)
  local out = copy(db)
  for i, setup in ipairs(out.setups) do
    if same_set(setup.members, connected) then
      table.remove(out.setups, i)
      return out, true
    end
  end
  return out, false
end

--- Snapshot how the monitors are laid out now as the setup for this
--- combination. A monitor exactly beside another (touching, tops or left
--- sides aligned) is saved relative to it; anything else as coordinates.
--- Ranks are the order given.
---
---@param db layouts.Db
---@param live { desc: string, x: integer, y: integer, w: integer, h: integer }[]  in rank order
---@return layouts.Db
function M.snapshot(db, live)
  local out = copy(db)
  local connected = {}
  for _, rect in ipairs(live) do
    connected[#connected + 1] = rect.desc
  end

  local _, how = M.find_setup(out, connected)
  local setup
  if how == "exact" then
    setup = select(1, M.find_setup(out, connected))
    setup.layout = {}
  else
    setup = { members = sorted(connected), layout = {} }
    local base = M.find_setup(out, connected)
    setup.primary = base and base.primary or nil
    out.setups[#out.setups + 1] = setup
  end

  -- left to right, top to bottom: each is placed against one already placed
  local order = { table.unpack(live) }
  table.sort(order, function(a, b)
    if a.x ~= b.x then
      return a.x < b.x
    end
    return a.y < b.y
  end)

  local rank_of = {}
  for i, rect in ipairs(live) do
    rank_of[rect.desc] = i
  end

  local done = {}
  for _, rect in ipairs(order) do
    local position = string.format("%d,%d", rect.x, rect.y)
    for _, other in ipairs(done) do
      if rect.x == other.x + other.w and rect.y == other.y then
        position = "right-of:" .. other.desc
      elseif rect.x == other.x and rect.y == other.y + other.h then
        position = "below:" .. other.desc
      elseif rect.x == other.x and rect.y + rect.h == other.y then
        position = "above:" .. other.desc
      elseif rect.x + rect.w == other.x and rect.y == other.y then
        position = "left-of:" .. other.desc
      end
      if position:find(":", 1, true) then
        break
      end
    end
    setup.layout[rect.desc] = { position = position, rank = rank_of[rect.desc] }
    done[#done + 1] = rect
  end

  return out
end

return M
