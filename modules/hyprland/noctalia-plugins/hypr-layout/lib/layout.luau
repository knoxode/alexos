--!strict
-- The layout panel's logic with no Noctalia in it, so `luau` can test it alone.
--
-- Toy example used in the comments: a laptop eDP-1 (1920x1080, scale 1) at 0,0
-- and a monitor DP-1 (3840x2160, scale 2, so 1920x1080 logical) at 1920,0.

local M = {}

export type Monitor = {
	name: string,
	x: number,
	y: number,
	width: number,
	height: number,
	scale: number,
	focused: boolean?,
}

export type Saved = { mode: string?, scale: number?, position: string?, rank: number? }

--- What `aos hypr monitor list --json` says about one monitor (the fields the panel uses).
export type Info = {
	name: string,
	description: string?,
	x: number,
	y: number,
	width: number,
	height: number,
	refresh: number?,
	scale: number,
	focused: boolean?,
	modes: { string }?,
	refresh_limit: number?, -- the highest refresh rate allowed now; nil when there is no limit (on AC)
	saved: Saved?,
}

export type Rect = {
	name: string,
	w: number, -- size on the map, in panel pixels
	h: number,
	tx: number, -- translateX / translateY to give it (see place)
	ty: number,
	focused: boolean,
}

--- A monitor's size in layout pixels. Hyprland positions monitors in these, not
--- in physical pixels: DP-1 above is 3840/2 = 1920 wide, so it ends at x = 3840.
function M.logical_size(m: Monitor): (number, number)
	local s = if m.scale > 0 then m.scale else 1
	return m.width / s, m.height / s
end

--- Rectangles for the map, scaled to fit max_w x max_h.
---
--- The panel has no absolute positioning, only columns that stack their
--- children, so each rectangle gets a translate that cancels the stacking: its
--- translateY is where it should be minus the height already used by the
--- rectangles before it. A at y=0 (h=100) and B at y=40: A.ty = 0, B.ty = 40-100.
function M.place(monitors: { Monitor }, max_w: number, max_h: number): ({ Rect }, number)
	if #monitors == 0 then
		return {}, 1
	end

	local minx, miny, maxx, maxy = math.huge, math.huge, -math.huge, -math.huge
	for _, m in monitors do
		local w, h = M.logical_size(m)
		minx = math.min(minx, m.x)
		miny = math.min(miny, m.y)
		maxx = math.max(maxx, m.x + w)
		maxy = math.max(maxy, m.y + h)
	end
	local factor = math.min(max_w / (maxx - minx), max_h / (maxy - miny))

	local rects: { Rect } = {}
	local used = 0
	for _, m in monitors do
		local w, h = M.logical_size(m)
		table.insert(rects, {
			name = m.name,
			w = w * factor,
			h = h * factor,
			tx = (m.x - minx) * factor,
			ty = (m.y - miny) * factor - used,
			focused = m.focused == true,
		})
		used += h * factor
	end
	return rects, factor
end

--- Centre the rectangles in the max_w x max_h map: a lone laptop is not pushed
--- into a corner. Shifting every rectangle by the same amount keeps the stacking
--- correction in place() valid, since it is relative to where each one started.
function M.center(rects: { Rect }, max_w: number, max_h: number): { Rect }
	local right, bottom = 0, 0
	for _, r in rects do
		right = math.max(right, r.tx + r.w)
	end
	-- The stack's total height is not the map's height: rebuild each rect's
	-- on-map top from its translate and the heights before it.
	local used = 0
	for _, r in rects do
		bottom = math.max(bottom, r.ty + used + r.h)
		used += r.h
	end
	local dx = math.max(0, (max_w - right) / 2)
	local dy = math.max(0, (max_h - bottom) / 2)
	local out: { Rect } = {}
	for _, r in rects do
		table.insert(out, {
			name = r.name,
			w = r.w,
			h = r.h,
			tx = r.tx + dx,
			ty = r.ty + dy,
			focused = r.focused,
		})
	end
	return out
end

--- The four edges of a monitor a dragged monitor can be dropped on.
M.SIDES = {
	{ edge = "left", position = "left-of" },
	{ edge = "right", position = "right-of" },
	{ edge = "top", position = "above" },
	{ edge = "bottom", position = "below" },
}

--- The value a drop zone carries: dropped on the right edge of DP-1 it is
--- "right-of:DP-1", which is what `aos hypr monitor set NAME --position` takes.
function M.zone_value(position: string, ref: string): string
	return position .. ":" .. ref
end

--- What a completed drop asks for: (the monitor to move, its new position), or
--- nil when dropped on itself (a monitor cannot sit next to itself).
function M.parse_drop(payload: string, value: string): (string?, string?)
	local ref = string.match(value, "^[%a%-]+:(.+)$")
	if ref == nil or ref == payload then
		return nil, nil
	end
	return payload, value
end

--- A change to one monitor. Any of the fields may be present.
export type Change = { position: string?, mode: string?, scale: string?, rank: string? }

--- Mode, scale and position can leave a screen unusable, so they are applied on
--- trial (aos hypr monitor set --confirm) and undone unless kept. A rank only
--- decides which workspaces a monitor owns, so it is applied outright.
function M.needs_confirm(change: Change): boolean
	return change.position ~= nil or change.mode ~= nil or change.scale ~= nil
end

--- The command that saves and applies a change. An argument list, never a shell
--- string, so a monitor name can never be misread as shell syntax.
---
--- `confirm` is the number of seconds to wait for "keep"; it is only added when
--- the change is one that needs it.
function M.set_argv(name: string, change: Change, resolve: string?, confirm: number?): { string }
	local argv = { "aos", "hypr", "monitor", "set", name }
	for _, key in { "position", "mode", "scale", "rank" } do
		local value = (change :: any)[key]
		if value ~= nil then
			table.insert(argv, "--" .. key)
			table.insert(argv, value)
		end
	end
	if resolve ~= nil then
		table.insert(argv, "--" .. resolve)
	end
	if confirm ~= nil and M.needs_confirm(change) then
		table.insert(argv, "--confirm")
		table.insert(argv, tostring(confirm))
	end
	return argv
end

--- A refusal because the place is taken starts "conflict:" (see aos hypr
--- monitor set). Returns the message and whether insert is on offer.
function M.conflict(stderr: string): { text: string, can_insert: boolean }?
	local text = string.match(stderr, "(conflict:.*)")
	if text == nil then
		return nil
	end
	return { text = text, can_insert = string.find(text, "resolve=insert", 1, true) ~= nil }
end

--- Keep what the panel needs from aos's JSON, in a stable order (left to right
--- is how people read a layout; the JSON order is whatever Hyprland reported).
function M.from_list(info: { monitors: { Info } }): { Info }
	local out: { Info } = {}
	for _, m in info.monitors do
		table.insert(out, m)
	end
	table.sort(out, function(a: Info, b: Info): boolean
		if a.x ~= b.x then
			return a.x < b.x
		end
		return a.name < b.name
	end)
	return out
end

-- ---- looks ----------------------------------------------------------------------

--- Each monitor gets its own accent, by position in the list. The roles are the
--- palette's, so they follow the theme; each has a _container fill and an
--- on_<role>_container text colour.
local ACCENTS = { "primary", "secondary", "tertiary" }

function M.accent(index: number): string
	return ACCENTS[((index - 1) % #ACCENTS) + 1]
end

--- A glyph by kind of connector: laptop panels are eDP, the rest are what is plugged in.
function M.glyph_for(name: string): string
	if string.find(name, "^eDP") or string.find(name, "^LVDS") then
		return "device-laptop"
	elseif string.find(name, "^HDMI") then
		return "device-tv"
	elseif string.find(name, "^HEADLESS") then
		return "ghost"
	end
	return "device-desktop"
end

-- ---- choices for the selects ----------------------------------------------------

export type Options = { labels: { string }, values: { string }, selected: number }

--- "1920x1080@144.00Hz" is how Hyprland lists a mode; `aos hypr monitor set
--- --mode` takes "1920x1080@144.00". The label is for people: "1920x1080  144 Hz".
local function mode_label(mode: string): string
	local size, rate = string.match(mode, "^(%d+x%d+)@([%d%.]+)")
	if size == nil then
		return mode
	end
	return string.format("%s  %s Hz", size, string.format("%g", tonumber(rate) :: number))
end

--- Is this mode ("1920x1080@144.00") faster than the monitor may run now? The
--- Hyprland config sets the limit, on battery; the panel only says so.
function M.is_blocked(m: Info, mode: string): boolean
	local rate = tonumber(string.match(mode, "@([%d%.]+)") or "")
	return m.refresh_limit ~= nil and rate ~= nil and rate > m.refresh_limit
end

--- What to announce while a limit blocks some of the listed modes, or nil.
function M.limit_notice(monitors: { Info }): { title: string, text: string }?
	for _, m in monitors do
		for _, mode in m.modes or {} do
			if M.is_blocked(m, mode) then
				return {
					title = string.format("On battery: modes above %d Hz are blocked", m.refresh_limit :: number),
					text = "You can still pick a faster one. It is saved, and used once you plug in.",
				}
			end
		end
	end
	return nil
end

--- The modes a monitor lists, one per size and rate, best first as Hyprland gives
--- them. `selected` is the one it is in now (0 when none matches).
function M.mode_options(m: Info): Options
	local labels, values = {}, {}
	local selected = 0
	local seen: { [string]: boolean } = {}
	for _, mode in m.modes or {} do
		local value = string.gsub(mode, "Hz$", "")
		if not seen[value] then
			seen[value] = true
			table.insert(labels, mode_label(mode) .. (if M.is_blocked(m, value) then " (blocked)" else ""))
			table.insert(values, value)
			local size, rate = string.match(mode, "^(%d+x%d+)@([%d%.]+)")
			if size == string.format("%dx%d", m.width, m.height) and math.abs((tonumber(rate) or 0) - (m.refresh or 0)) < 0.02 then
				selected = #values
			end
		end
	end
	return { labels = labels, values = values, selected = selected }
end

local SCALES = { "1", "1.25", "1.5", "1.75", "2", "2.5", "3" }

--- Scales worth offering, with the current one added if it is something else.
function M.scale_options(current: number): Options
	local values = table.clone(SCALES)
	local selected = 0
	for i, s in values do
		if math.abs(tonumber(s) :: number - current) < 0.001 then
			selected = i
		end
	end
	if selected == 0 then
		table.insert(values, 1, string.format("%g", current))
		selected = 1
	end
	local labels = {}
	for _, s in values do
		table.insert(labels, "scale " .. s)
	end
	return { labels = labels, values = values, selected = selected }
end

--- "auto" (no saved rank) and 1..count. Index 1 is auto and its value is "auto",
--- which `aos hypr monitor set --rank` does not take: callers check for it.
function M.rank_options(count: number, saved: number?): Options
	local labels, values = { "workspaces: auto" }, { "auto" }
	for i = 1, count do
		table.insert(labels, string.format("workspaces: rank %d", i))
		table.insert(values, tostring(i))
	end
	local selected = 1
	if saved ~= nil and saved >= 1 and saved <= count then
		selected = saved + 1
	end
	return { labels = labels, values = values, selected = selected }
end

--- Where else the monitor could go, for people who do not drag. Index 1 is a
--- placeholder ("move to ...") that does nothing.
function M.place_options(name: string, monitors: { Info }): Options
	local labels, values = { "move to ..." }, { "" }
	for _, other in monitors do
		if other.name ~= name then
			for _, side in M.SIDES do
				table.insert(labels, string.format("%s %s", string.gsub(side.position, "%-", " "), other.name))
				table.insert(values, M.zone_value(side.position, other.name))
			end
		end
	end
	return { labels = labels, values = values, selected = 1 }
end

return M
