--!strict
-- Hours over minutes. The minutes fill with colour as the seconds pass, and a
-- number that changes rolls away under the next one. Frames are drawn only while
-- something rolls or slides in; otherwise it is one update a second.

local FONT = "JetBrainsMono NF ExtraBold"
local SIZE = 400
local WIDTH = 500
local ROW = 360
-- Moves the digits to the middle of their row.
local RAISE = -76
local SLIDE_MS = 900
local ROLL_MS = 600

type Row = { text: string, before: string?, changedAt: number }

local shownAt = noctalia.nowMs()
local rows: { [string]: Row } = {}

local function eased(sinceMs: number, durationMs: number): number
	local left = 1 - math.clamp(sinceMs / durationMs, 0, 1)
	return 1 - left ^ 4
end

-- In a box of its own, since the text itself is taller than a row.
local function number(text: string, y: number, fill: number)
	return ui.column({ key = text, width = WIDTH, height = ROW, translateY = RAISE + y }, {
		ui.fillLabel({
			text = text,
			fontFamily = FONT,
			fontSize = SIZE,
			color = "on_surface",
			fillColor = "primary",
			fillProgress = fill,
			shadow = true,
		}),
	})
end

local function row(name: string, text: string, fill: number, delayMs: number, now: number)
	local state = rows[name]
	if state == nil then
		state = { text = text, before = nil, changedAt = 0 }
		rows[name] = state
	elseif state.text ~= text then
		state.before, state.text, state.changedAt = state.text, text, now
	end

	local rolled = eased(now - state.changedAt, ROLL_MS)
	local slid = eased(now - shownAt - delayMs, SLIDE_MS)
	local moving = rolled < 1 or slid < 1
	local children = { number(state.text, ROW * (1 - rolled), fill) }
	if rolled < 1 and state.before ~= nil then
		-- Laid out below the new number, so it is moved up by one row more.
		table.insert(children, number(state.before, -ROW * (1 + rolled), 1))
	end
	return ui.column({
		key = name,
		width = WIDTH,
		height = ROW,
		clip = true,
		opacity = slid,
		translateX = -160 * (1 - slid),
	}, children),
		moving
end

local function draw()
	local now = noctalia.nowMs()
	local seconds = tonumber(noctalia.formatTime("%S")) or 0
	local hours, hoursMove = row("hours", noctalia.formatTime("%H"), 1, 0, now)
	local minutes, minutesMove = row("minutes", noctalia.formatTime("%M"), seconds / 60, 150, now)
	desktopWidget.render(ui.column({ width = WIDTH, height = 2 * ROW }, { hours, minutes }))
	desktopWidget.setNeedsFrameTick(hoursMove or minutesMove)
end

function update()
	desktopWidget.setWantsSecondTicks(true)
	draw()
end

function onFrameTick()
	draw()
end
