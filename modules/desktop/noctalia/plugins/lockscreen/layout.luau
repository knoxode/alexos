--!strict
-- Puts the layout of lockscreen.nix on every connected screen, scaled to its size: at
-- login, and again when a screen is plugged in or changes. It goes in settings.toml
-- because Noctalia saves its own defaults there for a screen it has no layout for, and
-- that file wins over the rest of the configuration.

-- The screen that lockscreen.nix is written for.
local WIDTH, HEIGHT = 2560, 1440
local SETTINGS = `{noctalia.pluginDataDir()}/../../../../settings.toml`

-- Every screen seen since login, so one that comes back has its layout waiting.
local screens: { [string]: any } = {}

type Widget = {
	type: string,
	left: number?,
	right: number?,
	y: number,
	width: number,
	height: number,
	settings: { [string]: any },
}

local function toToml(value: any): string
	if type(value) ~= "table" then
		return noctalia.json.encode(value)
	end
	local fields = {}
	for key, field in value do
		table.insert(fields, `{noctalia.json.encode(key)} = {toToml(field)}`)
	end
	return `\{ {table.concat(fields, ", ")} }`
end

local function place(widget: Widget, screen: any)
	local scale = math.min(screen.width / WIDTH, screen.height / HEIGHT)
	return {
		type = widget.type,
		output = screen.name,
		cx = if widget.left then widget.left * scale else screen.width - (widget.right or 0) * scale,
		cy = screen.height / 2 + (widget.y - HEIGHT / 2) * scale,
		box_width = widget.width * scale,
		box_height = widget.height * scale,
		placement_width = screen.width,
		placement_height = screen.height,
		settings = widget.settings,
	}
end

local function apply()
	for _, screen in noctalia.outputs() do
		if screen.width > 0 and screen.height > 0 then
			screens[screen.name] = screen
		end
	end
	local current = noctalia.readFile(SETTINGS)
	if current == nil and noctalia.fileExists(SETTINGS) then
		return
	end
	local layout = noctalia.json.decode(noctalia.getConfig("layout") :: string) :: { [string]: Widget }
	local lines = {}
	-- Everything already in the file, except an earlier lock screen layout.
	local keep = true
	for _, line in string.split(current or "", "\n") do
		if string.sub(line, 1, 1) == "[" then
			keep = string.match(line, "^%[lockscreen_widgets[%].]") == nil
		end
		if keep then
			table.insert(lines, line)
		end
	end
	while lines[#lines] == "" do
		table.remove(lines)
	end
	table.insert(lines, "\n[lockscreen_widgets]\nenabled = true")
	for _, screen in screens do
		for name, widget in layout do
			table.insert(lines, `widget."{name}@{screen.name}" = {toToml(place(widget, screen))}`)
		end
	end
	if noctalia.writeFile(`{SETTINGS}.new`, table.concat(lines, "\n") .. "\n") then
		noctalia.renameFile(`{SETTINGS}.new`, SETTINGS)
	end
end

apply()
onOutputsChanged = apply
onConfigChanged = apply
