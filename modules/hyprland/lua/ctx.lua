--- ctx: an immutable snapshot of the world, taken once per event.
---
--- Everything a system needs to decide what to do is copied out of Hyprland
--- into plain Lua tables here. Systems then plan from the snapshot alone, so
--- the planning code runs (and is tested) without Hyprland, and what it saw
--- can be written to the log as it was.
---
--- Reading has no side effects: nothing is applied, no settings change.

local M = {}

---@class ctx.Workspace
---@field name string
---@field windows integer

---@class ctx.Monitor
---@field name string
---@field description string
---@field key string  what saved settings are kept under: the description, or port:NAME when the monitor reports none
---@field focused boolean
---@field width integer|nil
---@field height integer|nil
---@field refresh_rate number|nil  live refresh rate
---@field scale number|nil         live scale
---@field x integer|nil            live position
---@field y integer|nil
---@field active_workspace ctx.Workspace|nil
---@field available_modes { width: integer, height: integer, refresh_rate: number }[]

---@class ctx.Context
---@field monitors ctx.Monitor[]
---@field on_AC boolean
---@field has_battery boolean  false on machines that report no power source (desktops)
---@field policy table
---@field layouts? layouts.Db  the saved monitor arrangements (lib/layouts.lua)

local function snapshot_workspace(workspace)
  if not workspace then
    return nil
  end
  return { name = workspace.name, windows = workspace.windows or 0 }
end

--- Copy the fields systems use from a Hyprland monitor into a plain table.
---
---@param monitor table  an HL.Monitor, or any table with the same fields
---@return ctx.Monitor
function M.snapshot_monitor(monitor)
  local modes = {}
  for _, mode in ipairs(monitor.available_modes or {}) do
    modes[#modes + 1] = {
      width = mode.width,
      height = mode.height,
      refresh_rate = mode.refresh_rate,
    }
  end

  local description = monitor.description or ""

  return {
    name = monitor.name,
    description = description,
    -- Real monitors report a make, model and often a serial. A virtual output
    -- reports nothing: its port is then the only name it has.
    key = description ~= "" and description or ("port:" .. tostring(monitor.name)),
    focused = monitor.focused == true,
    width = monitor.width,
    height = monitor.height,
    refresh_rate = monitor.refresh_rate,
    scale = monitor.scale,
    x = type(monitor.position) == "table" and monitor.position.x or nil,
    y = type(monitor.position) == "table" and monitor.position.y or nil,
    active_workspace = snapshot_workspace(monitor.active_workspace),
    available_modes = modes,
  }
end

--- Take a snapshot.
---
---@param opts { policy: table, layouts?: layouts.Db, on_AC?: boolean, has_battery?: boolean, monitors?: table[], exclude?: string|table<string, boolean> }
---   policy:      the host policy table
---   layouts:     the saved monitor arrangements; nil means none
---   on_AC:       power state; nil means "no power state reported" (assume AC)
---   has_battery: defaults to whether on_AC was given
---   monitors:    override the monitor list (tests); default hl.get_monitors()
---   exclude:     a monitor name, or a set of names ({["DP-1"] = true}), to
---             leave out: monitors a monitor.removed event reported gone but
---             that Hyprland may still list
---@return ctx.Context
function M.read(opts)
  assert(type(opts) == "table" and type(opts.policy) == "table", "ctx.read needs a policy")

  local raw = opts.monitors or hl.get_monitors()
  local monitors = {}

  local exclude = opts.exclude
  if type(exclude) == "string" then
    exclude = { [exclude] = true }
  end
  exclude = exclude or {}

  for _, monitor in ipairs(raw) do
    if not exclude[monitor.name] then
      monitors[#monitors + 1] = M.snapshot_monitor(monitor)
    end
  end

  local on_AC = opts.on_AC

  -- A machine with no battery reports no power state. It is treated as being
  -- on AC, but it is not a laptop: has_battery tells the two apart, so
  -- power-source behaviour can be left out for it.
  local has_battery = opts.has_battery
  if has_battery == nil then
    has_battery = on_AC ~= nil
  end

  if on_AC == nil then
    on_AC = true
  end

  return { monitors = monitors, on_AC = on_AC, has_battery = has_battery, policy = opts.policy, layouts = opts.layouts }
end

return M
