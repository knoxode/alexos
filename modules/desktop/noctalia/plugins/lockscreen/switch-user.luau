--!strict
-- Opens the greeter for someone else, and leaves this session locked: see
-- modules/desktop/switch-user/switch-user.nix.

desktopWidget.render(ui.button({
	text = "Switch user",
	glyph = "users",
	variant = "ghost",
	fontSize = 20,
	glyphSize = 22,
	width = 220,
	height = 50,
	onClick = "switchUser",
}))

function switchUser()
	noctalia.runAsync({ "switch-user" })
end
