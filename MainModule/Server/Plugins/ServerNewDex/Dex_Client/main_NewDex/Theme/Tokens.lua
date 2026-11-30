--[[
	Color values of each theme mode. Components refer to these by role rather than by color.
]]

local rgb = Color3.fromRGB

return {
	Dark = {
		Background = rgb(17, 18, 22),
		Surface = rgb(24, 26, 31),
		SurfaceRaised = rgb(32, 34, 41),
		Field = rgb(15, 16, 20),
		Hover = rgb(40, 43, 52),
		Press = rgb(50, 54, 65),
		Selected = rgb(38, 66, 130),
		Border = rgb(48, 51, 61),
		BorderSubtle = rgb(36, 38, 46),
		Accent = rgb(92, 140, 255),
		OnAccent = rgb(255, 255, 255),
		Text = rgb(232, 234, 240),
		TextMuted = rgb(160, 166, 182),
		TextDisabled = rgb(108, 113, 128),
		Danger = rgb(255, 99, 99),
		IconTint = rgb(255, 255, 255),
	},
	Light = {
		Background = rgb(236, 238, 243),
		Surface = rgb(250, 251, 253),
		SurfaceRaised = rgb(255, 255, 255),
		Field = rgb(240, 242, 246),
		Hover = rgb(230, 233, 240),
		Press = rgb(218, 222, 232),
		Selected = rgb(196, 215, 255),
		Border = rgb(205, 210, 220),
		BorderSubtle = rgb(224, 227, 234),
		Accent = rgb(45, 98, 226),
		OnAccent = rgb(255, 255, 255),
		Text = rgb(27, 30, 38),
		TextMuted = rgb(84, 91, 107),
		TextDisabled = rgb(140, 147, 162),
		Danger = rgb(200, 40, 40),
		IconTint = rgb(150, 152, 162), -- The icons are made for dark backgrounds
	},
}
