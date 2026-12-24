--!strict
-- The album cover as a record: it turns while music plays, with the song's progress
-- around it, and a click plays or pauses. Hidden when no player is open.

local COVER = 330
local RING = COVER + 24
local WIDTH = 640
local HEIGHT = 560
-- Room for the bars that lockscreen.nix puts around the cover.
local BARS = 125
local DEGREES_PER_SECOND = 20

local angle = 0
local coverUrl = ""
local coverPath: string? = nil

-- Players give a file, or a link that has to be fetched first. Only the current
-- cover is kept.
local function loadCover(url: string)
	if url == coverUrl then
		return
	end
	coverUrl, coverPath = url, nil
	if string.sub(url, 1, 7) == "file://" then
		coverPath = noctalia.string.urlDecode(string.sub(url, 8))
	elseif string.sub(url, 1, 8) == "https://" then
		local directory = noctalia.pluginDataDir()
		if directory == nil then
			return
		end
		local name = string.sub(noctalia.string.urlEncode(url), -100)
		for _, old in noctalia.listDir(directory) or {} do
			if string.sub(old, 1, #name) ~= name then
				noctalia.removeFile(`{directory}/{old}`)
			end
		end
		noctalia.download(url, `{directory}/{name}`, function(ok: boolean)
			if ok and url == coverUrl then
				coverPath = `{directory}/{name}`
				update()
			end
		end)
	end
end

local function cover()
	if coverPath == nil then
		return ui.glyph({ name = "music", size = COVER / 3, color = "on_surface" })
	end
	return ui.image({
		path = coverPath,
		width = COVER,
		height = COVER,
		radius = COVER / 2,
		fit = "cover",
		rotation = angle,
	})
end

function update()
	local player = noctalia.mediaPlayer()
	desktopWidget.setVisible(player ~= nil)
	desktopWidget.setNeedsFrameTick(player ~= nil and player.status == "Playing")
	if player == nil then
		return
	end
	loadCover(player.artUrl)
	local progress = if player.lengthMs > 0 then player.positionMs / player.lengthMs else 0
	desktopWidget.render(ui.column({ width = WIDTH, height = HEIGHT, align = "center" }, {
		ui.ring({
			width = RING,
			height = RING,
			thickness = 5,
			progress = progress,
			fill = "primary",
			track = "on_surface/0.2",
		}),
		-- After the ring, which would otherwise take the clicks.
		ui.column({
			width = RING,
			height = RING,
			align = "center",
			justify = "center",
			translateY = -RING,
			onClick = "playPause",
		}, { cover() }),
		ui.column({ align = "center", gap = 4, translateY = BARS - RING }, {
			ui.label({ text = player.title, fontSize = 30, fontWeight = "bold", maxWidth = WIDTH, maxLines = 1, shadow = true }),
			ui.label({
				text = table.concat(player.artists, ", "),
				fontSize = 22,
				maxWidth = WIDTH,
				maxLines = 1,
				shadow = true,
			}),
		}),
	}))
end

function onFrameTick(deltaMs: string)
	angle = (angle + DEGREES_PER_SECOND * (tonumber(deltaMs) or 0) / 1000) % 360
	update()
end

function playPause()
	noctalia.runAsync({ "noctalia", "msg", "media", "toggle" })
end
