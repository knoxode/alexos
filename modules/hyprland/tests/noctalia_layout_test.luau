-- Tests for the Noctalia layout panel's logic (noctalia-plugins/hypr-layout/lib/layout.luau).
-- Run with Luau, from anywhere:  luau modules/hyprland/tests/noctalia_layout_test.luau
-- (Luau's own CLI wants require() without the extension; Noctalia wants it with .luau.
-- The panel does the second, this test the first, and layout.luau requires nothing.)

local layout = require("../noctalia-plugins/hypr-layout/lib/layout")

local passed, failed = 0, 0

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		print("FAIL " .. name .. "\n     " .. tostring(err))
	end
end

local function eq(actual: any, expected: any, what: string?)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
	end
end

local function near(actual: number, expected: number, what: string)
	if math.abs(actual - expected) > 1e-6 then
		error(string.format("%s: expected %g, got %g", what, expected, actual), 2)
	end
end

-- The toy example from layout.luau.
local laptop = { name = "eDP-1", x = 0, y = 0, width = 1920, height = 1080, scale = 1, focused = true }
local big = { name = "DP-1", x = 1920, y = 0, width = 3840, height = 2160, scale = 2, focused = false }

test("logical size divides by the scale", function()
	local w, h = layout.logical_size(big)
	eq(w, 1920)
	eq(h, 1080)
	local fw = layout.logical_size({ name = "x", x = 0, y = 0, width = 2880, height = 1800, scale = 1.5 })
	eq(fw, 1920, "fractional scale")
end)

test("a bad scale is treated as 1, never a divide by zero", function()
	local w = layout.logical_size({ name = "x", x = 0, y = 0, width = 800, height = 600, scale = 0 })
	eq(w, 800)
end)

test("two monitors side by side fit the map and sit at the right place", function()
	local rects, factor = layout.place({ laptop, big }, 640, 220)
	near(factor, 640 / 3840, "factor is limited by the width: 3840 logical px wide")
	eq(#rects, 2)
	near(rects[1].w, 1920 * factor, "laptop width")
	near(rects[2].w, 1920 * factor, "the scale-2 monitor is as wide as the laptop on the map")
	near(rects[2].tx, 1920 * factor, "second monitor starts after the first")
	near(rects[1].ty, 0, "first monitor has no vertical offset")
	near(rects[2].ty, -rects[1].h, "second sits at y=0 but stacks below the first, so its offset cancels that")
	eq(rects[1].focused, true)
	eq(rects[2].focused, false)
end)

test("a monitor above another is offset by the height already used", function()
	local top = { name = "T", x = 0, y = 0, width = 1000, height = 500, scale = 1 }
	local bottom = { name = "B", x = 0, y = 500, width = 1000, height = 500, scale = 1 }
	local rects = layout.place({ top, bottom }, 100, 100)
	near(rects[1].ty, 0, "top")
	near(rects[2].ty, 0, "bottom: wanted 50 (500 * 0.1), stacked at 50, so no offset")
	local staggered = layout.place({ top, { name = "S", x = 1000, y = 250, width = 1000, height = 500, scale = 1 } }, 200, 200)
	-- factor = min(200/2000, 200/750) = 0.1; S wants y = 25, stacked at 50: offset -25
	near(staggered[2].ty, -25, "staggered")
	near(staggered[2].tx, 100, "staggered x")
end)

test("monitors at negative positions are shifted to the corner of the map", function()
	local left = { name = "L", x = -1920, y = 0, width = 1920, height = 1080, scale = 1 }
	local rects = layout.place({ left, laptop }, 640, 220)
	near(rects[1].tx, 0, "leftmost monitor is at the corner")
	near(rects[2].tx, rects[1].w, "the next starts where it ends")
end)

test("a lone monitor is centred on the map; side by side ones only vertically", function()
	local alone = layout.center(layout.place({ laptop }, 640, 400), 640, 400)
	near(alone[1].tx, (640 - alone[1].w) / 2, "centred across")
	near(alone[1].ty, (400 - alone[1].h) / 2, "centred down")
	local rects = layout.place({ laptop, big }, 640, 220)
	local centred = layout.center(rects, 640, 220)
	near(centred[1].tx, 0, "two monitors fill the width: no shift across")
	local used = rects[1].h
	local top1 = centred[1].ty
	local top2 = centred[2].ty + used
	near(top1, top2, "both still start at the same height after centring")
	near(top1, (220 - rects[1].h) / 2, "centred down")
	eq(centred[2].name, "DP-1")
end)

test("centring never moves a rectangle off the map (a stack taller than the map)", function()
	local a = { name = "A", x = 0, y = 0, width = 100, height = 400, scale = 1 }
	local b = { name = "B", x = 0, y = 400, width = 100, height = 400, scale = 1 }
	local centred = layout.center(layout.place({ a, b }, 500, 100), 500, 100)
	assert(centred[1].tx >= 0 and centred[1].ty >= 0, "not shifted negative")
end)

test("nothing connected gives no rectangles", function()
	local rects = layout.place({}, 640, 220)
	eq(#rects, 0)
end)

test("a drop on an edge asks for that position", function()
	local name, position = layout.parse_drop("eDP-1", layout.zone_value("right-of", "DP-1"))
	eq(name, "eDP-1")
	eq(position, "right-of:DP-1")
	local n2, p2 = layout.parse_drop("DP-1", layout.zone_value("above", "HDMI-A-1"))
	eq(n2, "DP-1")
	eq(p2, "above:HDMI-A-1")
end)

test("a drop on the monitor's own edges asks for nothing", function()
	local name, position = layout.parse_drop("DP-1", layout.zone_value("left-of", "DP-1"))
	eq(name, nil)
	eq(position, nil)
end)

test("a malformed zone value asks for nothing", function()
	local name = layout.parse_drop("DP-1", "garbage")
	eq(name, nil)
end)

test("the command is an argument list, with the monitor name as one argument", function()
	local argv = layout.set_argv("DP-1", { position = "right-of:eDP-1" }, nil, nil)
	eq(table.concat(argv, "|"), "aos|hypr|monitor|set|DP-1|--position|right-of:eDP-1")
	local odd = layout.set_argv("a b; rm -rf", { position = "left-of:x" }, "replace", nil)
	eq(odd[5], "a b; rm -rf", "kept whole, never parsed")
	eq(odd[#odd], "--replace")
	eq(layout.set_argv("DP-1", { position = "above:eDP-1" }, "insert", nil)[8], "--insert")
end)

test("mode, scale and position are applied on trial; a rank is not", function()
	eq(table.concat(layout.set_argv("DP-1", { scale = "1.5" }, nil, 10), "|"), "aos|hypr|monitor|set|DP-1|--scale|1.5|--confirm|10")
	eq(table.concat(layout.set_argv("DP-1", { mode = "2560x1440@144.00" }, nil, 10), "|"), "aos|hypr|monitor|set|DP-1|--mode|2560x1440@144.00|--confirm|10")
	local pos = layout.set_argv("DP-1", { position = "right-of:eDP-1" }, "insert", 10)
	eq(table.concat(pos, "|"), "aos|hypr|monitor|set|DP-1|--position|right-of:eDP-1|--insert|--confirm|10")
	eq(table.concat(layout.set_argv("DP-1", { rank = "2" }, nil, 10), "|"), "aos|hypr|monitor|set|DP-1|--rank|2", "no --confirm for a rank")
	eq(table.concat(layout.set_argv("DP-1", { scale = "2" }, nil, nil), "|"), "aos|hypr|monitor|set|DP-1|--scale|2", "no confirm asked for")
	eq(layout.needs_confirm({ rank = "1" }), false)
	eq(layout.needs_confirm({ scale = "1" }), true)
end)

test("a taken place is a conflict, and insert is offered only when the CLI says so", function()
	local both = layout.conflict("conflict: DP-1 and eDP-1 both want 0,0. resolve=replace or resolve=insert")
	assert(both ~= nil)
	eq(both.can_insert, true)
	local only = layout.conflict("noise\nconflict: taken. resolve=replace")
	assert(only ~= nil)
	eq(only.can_insert, false)
	eq(string.sub(only.text, 1, 9), "conflict:", "the text starts at the conflict, not the noise")
	eq(layout.conflict("monitors.set: unknown monitor"), nil)
end)

test("from_list orders left to right, then by name", function()
	local info = {
		monitors = {
			{ name = "B", x = 1920, y = 0, width = 1920, height = 1080, scale = 1 },
			{ name = "Z", x = 0, y = 0, width = 1920, height = 1080, scale = 1 },
			{ name = "A", x = 0, y = 0, width = 1920, height = 1080, scale = 1 },
		},
	}
	local out = layout.from_list(info)
	eq(out[1].name, "A")
	eq(out[2].name, "Z")
	eq(out[3].name, "B")
end)

test("accents cycle through the three palette roles", function()
	eq(layout.accent(1), "primary")
	eq(layout.accent(2), "secondary")
	eq(layout.accent(3), "tertiary")
	eq(layout.accent(4), "primary")
end)

test("glyphs go by connector kind", function()
	eq(layout.glyph_for("eDP-1"), "device-laptop")
	eq(layout.glyph_for("HDMI-A-1"), "device-tv")
	eq(layout.glyph_for("DP-2"), "device-desktop")
	eq(layout.glyph_for("HEADLESS-3"), "ghost")
end)

local panel_info = {
	name = "eDP-1", x = 0, y = 0, width = 1920, height = 1080, refresh = 60, scale = 1,
	modes = { "1920x1080@144.00Hz", "1920x1080@59.99Hz", "1920x1080@59.99Hz", "1280x720@60.00Hz" },
}

test("mode options: one per mode, values the CLI takes, the current one selected", function()
	local o = layout.mode_options(panel_info)
	eq(#o.values, 3, "the duplicate is dropped")
	eq(o.values[1], "1920x1080@144.00", "no Hz suffix: that is what --mode takes")
	eq(o.labels[1], "1920x1080  144 Hz")
	eq(o.labels[2], "1920x1080  59.99 Hz")
	eq(o.selected, 2, "60 Hz panel runs the 59.99 mode (within a hundredth)")
end)

test("mode options: a mode that matches nothing selects nothing", function()
	local odd = table.clone(panel_info)
	odd.refresh = 75
	eq(layout.mode_options(odd).selected, 0)
	odd.modes = nil
	eq(#layout.mode_options(odd).values, 0, "no modes listed")
end)

test("a refresh limit marks the faster modes, which can still be picked, and is announced", function()
	eq(layout.limit_notice({ panel_info }), nil, "no limit, nothing to say")
	local held = table.clone(panel_info)
	held.refresh_limit = 60.01
	local o = layout.mode_options(held)
	eq(o.labels[1], "1920x1080  144 Hz (blocked)")
	eq(o.labels[2], "1920x1080  59.99 Hz")
	eq(o.values[1], "1920x1080@144.00", "the value stays what --mode takes")
	local notice = layout.limit_notice({ panel_info, held })
	assert(notice ~= nil)
	eq(notice.title, "On battery: modes above 60 Hz are blocked")
	eq(layout.is_blocked(held, "1920x1080@144"), true, "a saved mode")
	eq(layout.is_blocked(held, "1920x1080"), false, "a mode with no rate")
	held.modes = { "1920x1080@60.00Hz" }
	eq(layout.limit_notice({ held }), nil, "no listed mode is blocked")
end)

test("scale options: the usual ones, plus an unusual current scale first", function()
	local usual = layout.scale_options(1.5)
	eq(usual.values[usual.selected], "1.5")
	eq(usual.labels[1], "scale 1")
	local odd = layout.scale_options(1.33)
	eq(odd.values[1], "1.33")
	eq(odd.selected, 1)
	eq(#odd.values, 8)
	eq(layout.scale_options(1.0000001).values[1], "1", "rounding noise is the usual scale")
end)

test("rank options: auto, then 1 to the number of monitors", function()
	local none = layout.rank_options(3, nil)
	eq(#none.values, 4)
	eq(none.selected, 1, "no saved rank means auto")
	eq(none.values[1], "auto")
	local two = layout.rank_options(3, 2)
	eq(two.selected, 3)
	eq(two.values[two.selected], "2")
	eq(layout.rank_options(2, 9).selected, 1, "a saved rank beyond the monitors falls back to auto")
end)

test("place options: the other monitors' four sides, never itself", function()
	local others = {
		{ name = "eDP-1", x = 0, y = 0, width = 1920, height = 1080, scale = 1 },
		{ name = "DP-1", x = 1920, y = 0, width = 1920, height = 1080, scale = 1 },
	}
	local o = layout.place_options("eDP-1", others)
	eq(#o.values, 5, "a placeholder and four sides of DP-1")
	eq(o.values[1], "", "the placeholder")
	eq(o.labels[2], "left of DP-1")
	eq(o.values[3], "right-of:DP-1")
	eq(o.selected, 1)
	eq(#layout.place_options("x", { { name = "x", x = 0, y = 0, width = 1, height = 1, scale = 1 } }).values, 1, "alone: only the placeholder")
end)

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
	error("tests failed")
end
