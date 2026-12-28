-- The monitor layout panel. It draws what `aos hypr monitor list --json` says and
-- turns a drag, or a choice in a card, into `aos hypr monitor set ...`.
--
-- It holds no layout rules: whether a place is free, which workspaces a monitor
-- owns, what gets saved and the undo timer are all `aos hypr monitor` and the
-- Hyprland config, so the panel and the command line cannot disagree. Anything
-- that could leave a screen unusable (mode, scale, position) is applied on trial:
-- it is undone after CONFIRM_SECONDS unless kept, by a systemd timer that does not
-- depend on this panel staying open.

local layout = require("./lib/layout.luau")

local MAP_W, MAP_H = 700, 230
local CONFIRM_SECONDS = 10

-- State. render() draws from these and nothing else.
local monitors = {} -- from aos hypr monitor list --json, left to right
local status = "" -- the last thing worth telling the user
local failed = false -- whether status is an error
local pending = nil -- a refused move waiting for "replace" or "insert"
local trial = nil -- a change waiting to be kept: { deadline, total, summary }
local limits = nil -- the config's refresh rate limits as last read: a change means look again
local look_again = false -- whether to read the monitors once more at the next tick
local can_confirm = false -- whether the installed aos knows --confirm

local render

-- ---- running aos ---------------------------------------------------------------

local function now_seconds()
	return noctalia.nowMs() / 1000
end

local function trimmed(text)
	return (tostring(text):gsub("%s+$", ""))
end

local function refresh()
	noctalia.runAsync({ "aos", "hypr", "monitor", "list", "--json" }, function(result)
		if result.exitCode ~= 0 then
			status, failed = "could not read the monitors: " .. trimmed(result.stderr), true
		else
			local info, err = noctalia.json.decode(result.stdout)
			if info then
				monitors = layout.from_list(info)
			else
				status, failed = "unreadable answer from aos: " .. tostring(err), true
			end
		end
		render()
	end)
end

-- The config writes this file whenever the power source or the monitors change.
-- Only its text is compared here; what it means comes from aos, like the rest.
local function limits_changed()
	local state = noctalia.getenv("XDG_STATE_HOME") or noctalia.expandPath("~/.local/state")
	local before = limits
	limits = noctalia.readFile(state .. "/hypr/monitor-limits.json")
	return limits ~= before
end

-- Is a change waiting to be kept (adopt it, e.g. when the panel was reopened
-- mid-countdown), and does this aos have the undo timer at all? Without it a
-- change is applied outright and the panel says so.
local function check_trial(done)
	noctalia.runAsync({ "aos", "hypr", "monitor", "pending", "--json" }, function(result)
		can_confirm = result.exitCode == 0
		trial = nil
		if can_confirm then
			local info = noctalia.json.decode(result.stdout)
			if info and info.deadline then
				trial = { deadline = info.deadline, total = math.max(info.seconds_left, 1), summary = info.summary }
			end
		end
		if done then
			done()
		end
		render()
	end)
end

-- Ask for a change. `resolve` is nil, "replace" or "insert".
local function apply(name, change, resolve)
	status, failed, pending = "applying ...", false, nil
	render()
	local argv = layout.set_argv(name, change, resolve, can_confirm and CONFIRM_SECONDS or nil)
	noctalia.runAsync(argv, function(result)
		if result.exitCode == 0 then
			status, failed = "", false
			if can_confirm and layout.needs_confirm(change) then
				check_trial(refresh)
			else
				status = trimmed(result.stdout)
				refresh()
			end
		else
			local conflict = layout.conflict(result.stderr)
			if conflict then
				pending = { name = name, change = change, conflict = conflict }
				status, failed = "that place is taken", true
			else
				status, failed = trimmed(result.stderr), true
			end
			refresh()
		end
	end)
end

local function keep()
	noctalia.runAsync({ "aos", "hypr", "monitor", "keep" }, function(result)
		trial = nil
		status, failed = (result.exitCode == 0) and "Kept." or trimmed(result.stderr), result.exitCode ~= 0
		refresh()
	end)
end

local function undo()
	status, failed = "undoing ...", false
	noctalia.runAsync({ "aos", "hypr", "monitor", "revert" }, function(result)
		trial = nil
		status, failed = (result.exitCode == 0) and "Undone: the monitors are as they were." or trimmed(result.stderr), result.exitCode ~= 0
		refresh()
	end)
end

-- ---- pieces --------------------------------------------------------------------

local function accent_of(name)
	for i, m in ipairs(monitors) do
		if m.name == name then
			return layout.accent(i)
		end
	end
	return "primary"
end

-- A chevron in a drop zone: faint, so the places a monitor can land are visible
-- before a drag. The host lights the zone under the pointer while dragging.
local function chevron(edge)
	local glyph = { left = "chevron-left", right = "chevron-right", top = "chevron-up", bottom = "chevron-down" }
	return ui.glyph({ name = glyph[edge], size = 14, color = "on_surface/0.35" })
end

-- One monitor on the map: a drag handle in the middle, a drop zone on each edge.
local function monitor_box(rect, m, accent)
	local zones = {}
	for _, side in ipairs(layout.SIDES) do
		local horizontal = side.edge == "left" or side.edge == "right"
		zones[side.edge] = ui.dropZone({
			key = "zone-" .. side.edge .. "-" .. rect.name,
			accepts = { "monitor" },
			value = layout.zone_value(side.position, rect.name),
			onDrop = "onDrop",
			width = horizontal and rect.w * 0.2 or nil,
			height = (not horizontal) and rect.h * 0.26 or nil,
			align = "center",
			justify = "center",
			radius = 6,
		}, { chevron(side.edge) })
	end

	local rate = m.refresh and string.format(" · %g Hz", m.refresh) or ""
	local handle = ui.dragSource({
		key = "handle-" .. rect.name,
		dragType = "monitor",
		payload = rect.name,
		flexGrow = 1,
		tooltip = "drag onto the edge of another monitor",
	}, {
		ui.column({ align = "center", justify = "center", flexGrow = 1, gap = 2 }, {
			ui.glyph({ name = layout.glyph_for(rect.name), size = 22, color = accent }),
			ui.label({ text = rect.name, fontWeight = "bold", fontSize = 13, maxLines = 1, color = "on_" .. accent .. "_container" }),
			ui.label({
				text = string.format("%gx%g%s", m.width, m.height, rate),
				fontSize = 10,
				maxLines = 1,
				color = "on_" .. accent .. "_container/0.75",
			}),
		}),
	})

	return ui.column({
		key = "out-" .. rect.name,
		width = rect.w,
		height = rect.h,
		fill = accent .. "_container",
		border = rect.focused and accent or (accent .. "/0.45"),
		borderWidth = rect.focused and 2 or 1,
		radius = 10,
		gap = 0,
		translateX = rect.tx,
		translateY = rect.ty,
	}, {
		zones.top,
		ui.row({ flexGrow = 1, gap = 0 }, { zones.left, handle, zones.right }),
		zones.bottom,
	})
end

local function map()
	if #monitors == 0 then
		return ui.label({ text = "no monitors reported" })
	end
	local rects = layout.center(layout.place(monitors, MAP_W, MAP_H), MAP_W, MAP_H)
	local boxes = {}
	local stack = 0
	for i, rect in ipairs(rects) do
		local m
		for _, candidate in ipairs(monitors) do
			if candidate.name == rect.name then
				m = candidate
			end
		end
		boxes[i] = monitor_box(rect, m, layout.accent(i))
		stack += rect.h
	end
	-- The stacked rectangles are taller than the map with several monitors, and a
	-- column squashes children that do not fit. So the inner column is as tall as
	-- the whole stack, the outer one shows only the map's height, and each
	-- rectangle is translated up into view (see layout.place).
	return ui.column({ width = MAP_W, height = MAP_H, clip = true, align = "start" }, {
		ui.column({ gap = 0, align = "start", width = MAP_W, height = math.max(stack, MAP_H) }, boxes),
	})
end

-- The select of one card. `options` is a layout.Options; `pick` gets the chosen value.
local function chooser(key, options, pick, placeholder)
	if #options.values == 0 then
		return ui.label({ text = placeholder or "-", fontSize = 11, flexGrow = 1 })
	end
	return ui.select({
		key = key,
		options = options.labels,
		selectedIndex = options.selected > 0 and (options.selected - 1) or nil,
		placeholder = placeholder,
		controlSize = "sm",
		flexGrow = 1,
		onChange = function(index)
			-- ui.select counts from 0 (selectedIndex 0 shows the first option).
			local i = (tonumber(index) or -1) + 1
			if i >= 1 and i <= #options.values then
				pick(options.values[i], i)
			end
		end,
	})
end

local function card(i, m)
	local accent = layout.accent(i)
	local saved = m.saved or {}

	local mode = layout.mode_options(m)
	local scale = layout.scale_options(m.scale)
	local rank = layout.rank_options(#monitors, saved.rank)
	local place = layout.place_options(m.name, monitors)

	local facts = string.format("%gx%g", m.width, m.height)
	if m.refresh then
		facts = facts .. string.format(" · %g Hz", m.refresh)
	end
	facts = facts .. string.format(" · scale %g · at %g,%g", m.scale, m.x, m.y)
	if saved.mode and layout.is_blocked(m, saved.mode) then
		facts = facts .. " · " .. saved.mode .. " Hz once plugged in"
	end

	local selects = {
		chooser("mode-" .. m.name, mode, function(value)
			apply(m.name, { mode = value }, nil)
		end, "mode"),
		chooser("scale-" .. m.name, scale, function(value)
			apply(m.name, { scale = value }, nil)
		end, "scale"),
		chooser("rank-" .. m.name, rank, function(value)
			if value ~= "auto" then
				apply(m.name, { rank = value }, nil)
			end
		end, "workspaces"),
	}
	if #place.values > 1 then
		table.insert(selects, chooser("place-" .. m.name, place, function(value)
			if value ~= "" then
				apply(m.name, { position = value }, nil)
			end
		end, "move to ..."))
	end

	return ui.row({
		key = "card-" .. m.name,
		fill = "surface_container",
		radius = 12,
		gap = 12,
		padding = 10,
		align = "stretch",
	}, {
		ui.box({ width = 5, fill = accent, radius = 3 }),
		ui.column({ gap = 8, flexGrow = 1 }, {
			ui.row({ gap = 8, align = "center" }, {
				ui.glyph({ name = layout.glyph_for(m.name), size = 18, color = accent }),
				ui.label({ text = m.name, fontWeight = "bold" }),
				ui.label({
					text = (m.description ~= "" and m.description) or "no description (headless)",
					fontSize = 11,
					color = "on_surface_variant",
					maxLines = 1,
					flexGrow = 1,
				}),
				m.focused and ui.glyph({ name = "focus-2", size = 14, color = accent }) or ui.spacer({}),
			}),
			ui.label({ text = facts, fontSize = 11, color = "on_surface_variant" }),
			ui.row({ gap = 8 }, selects),
		}),
	})
end

local function banner()
	if not trial then
		return nil
	end
	local left = math.max(0, math.ceil(trial.deadline - now_seconds()))
	return ui.row({
		key = "trial",
		fill = "primary_container",
		radius = 14,
		padding = 12,
		gap = 12,
		align = "center",
	}, {
		ui.ring({
			width = 46,
			height = 46,
			progress = math.min(1, left / trial.total),
			fill = "primary",
			track = "primary/0.25",
			thickness = 5,
		}),
		ui.column({ flexGrow = 1, gap = 2 }, {
			ui.label({ text = "Keep these settings?", fontWeight = "bold", fontSize = 14, color = "on_primary_container" }),
			ui.label({
				text = string.format("%s  -  undoing in %d s", trial.summary, left),
				fontSize = 11,
				maxLines = 2,
				color = "on_primary_container/0.8",
			}),
		}),
		ui.button({ text = "Keep", variant = "primary", glyph = "check", onClick = "onKeep" }),
		ui.button({ text = "Undo now", variant = "outline", glyph = "arrow-back-up", onClick = "onUndo" }),
	})
end

-- Says that the faster modes are blocked, while they are. Amber whatever the
-- theme: the palette has no warning role, and its error colour is for failures.
local AMBER, ON_AMBER = "#ffb300", "#241a00"

local function limit_banner()
	local notice = layout.limit_notice(monitors)
	if not notice then
		return nil
	end
	return ui.row({
		key = "limit",
		fill = AMBER,
		radius = 14,
		padding = 12,
		gap = 12,
		align = "center",
	}, {
		ui.glyph({ name = "battery-2", size = 22, color = ON_AMBER }),
		ui.column({ flexGrow = 1, gap = 2 }, {
			ui.label({ text = notice.title, fontWeight = "bold", fontSize = 13, color = ON_AMBER }),
			ui.label({ text = notice.text, fontSize = 11, maxLines = 2, color = ON_AMBER }),
		}),
	})
end

local function message()
	local rows = {}
	if status ~= "" then
		table.insert(rows, ui.label({ text = status, fontSize = 12, maxLines = 4, color = failed and "error" or "on_surface_variant" }))
	end
	if pending then
		table.insert(rows, ui.label({ text = pending.conflict.text, fontSize = 11, maxLines = 5 }))
		local buttons = { ui.button({ text = "Replace", variant = "primary", onClick = "onReplace" }) }
		if pending.conflict.can_insert then
			table.insert(buttons, ui.button({ text = "Insert", variant = "secondary", onClick = "onInsert" }))
		end
		table.insert(buttons, ui.button({ text = "Cancel", variant = "ghost", onClick = "onCancel" }))
		table.insert(rows, ui.row({ gap = 8 }, buttons))
	end
	if not can_confirm then
		table.insert(rows, ui.label({
			text = "Changes apply at once: this aos has no undo timer yet (after the next switch they can be undone).",
			fontSize = 11,
			color = "on_surface_variant",
		}))
	end
	return ui.column({ gap = 6 }, rows)
end

render = function()
	local cards = {}
	for i, m in ipairs(monitors) do
		cards[i] = card(i, m)
	end

	local body = {
		ui.row({ align = "center", gap = 10 }, {
			ui.glyph({ name = "layout-board", size = 22, color = "primary" }),
			ui.column({ flexGrow = 1 }, {
				ui.label({ text = "Monitors", fontSize = 17, fontWeight = "bold" }),
				ui.label({
					text = string.format("%d connected  -  drag one onto the edge of another", #monitors),
					fontSize = 11,
					color = "on_surface_variant",
				}),
			}),
			ui.button({ glyph = "x", variant = "ghost", onClick = "onCloseClicked" }),
		}),
	}
	local b = banner()
	if b then
		table.insert(body, b)
	end
	local l = limit_banner()
	if l then
		table.insert(body, l)
	end
	table.insert(body, ui.column({ fill = "surface_container_low", radius = 14, padding = 14, align = "center" }, { map() }))
	table.insert(body, message())
	table.insert(body, ui.scroll({ gap = 8, flexGrow = 1 }, cards))

	panel.render(ui.column({ gap = 12, padding = 16, fill = "surface", radius = 16, flexGrow = 1 }, body))
end

-- ---- callbacks -----------------------------------------------------------------

function onOpen(_context)
	status, failed, pending, trial = "", false, nil, nil
	panel.setWantsSecondTicks(true)
	limits_changed()
	render()
	check_trial(refresh)
end

-- Once a second while open: the power source, and the countdown. When that runs
-- out the timer has already undone the change, so just look again.
function update()
	-- Looking a second time shows the refresh rate after the monitor has switched.
	if limits_changed() then
		look_again = true
		refresh()
	elseif look_again then
		look_again = false
		refresh()
	end
	if trial then
		if trial.deadline - now_seconds() <= 0 then
			trial = nil
			status, failed = "Undone: the monitors are as they were.", false
			refresh()
		else
			render()
		end
	end
end

function onDrop(payload, value)
	local name, position = layout.parse_drop(payload, value)
	if name and position then
		apply(name, { position = position }, nil)
	end
end

function onKeep()
	keep()
end

function onUndo()
	undo()
end

function onReplace()
	if pending then
		apply(pending.name, pending.change, "replace")
	end
end

function onInsert()
	if pending then
		apply(pending.name, pending.change, "insert")
	end
end

function onCancel()
	pending, status, failed = nil, "", false
	render()
end

function onCloseClicked()
	panel.close()
end

-- Test hooks: `noctalia msg plugin alexos/hypr-layout:layout all drop 'DP-1|right-of:eDP-1'`
-- takes the same path as a completed drag; `set 'DP-1|scale|1.5'` as a card's choice.
function onIpc(event, payload)
	if event == "drop" then
		local name, value = string.match(tostring(payload), "^(.-)|(.+)$")
		if name then
			onDrop(name, value)
		end
	elseif event == "set" then
		local name, key, value = string.match(tostring(payload), "^(.-)|(.-)|(.+)$")
		if name then
			apply(name, { [key] = value }, nil)
		end
	elseif event == "keep" then
		onKeep()
	elseif event == "undo" then
		onUndo()
	elseif event == "replace" then
		onReplace()
	elseif event == "insert" then
		onInsert()
	elseif event == "cancel" then
		onCancel()
	elseif event == "refresh" then
		refresh()
	end
end
