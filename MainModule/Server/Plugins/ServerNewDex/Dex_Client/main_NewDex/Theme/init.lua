--[[
	The active theme. Theme.color returns a state, so bound properties follow mode changes automatically.
]]

local State = require(script.Parent.Core.State)
local Tokens = require(script.Tokens)

local Theme = {
	Mode = State.value("Dark"),
	Font = Enum.Font.BuilderSans,
	FontBold = Enum.Font.BuilderSansBold,
	Text = { Small = 13, Body = 14, Title = 15, Display = 28 },
	Radius = { Small = UDim.new(0, 4), Medium = UDim.new(0, 6), Large = UDim.new(0, 10), Full = UDim.new(1, 0) },
	Control = 24, -- Height of buttons and fields
	Motion = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

local colors = {}
for name, color in Tokens.Dark do
	colors[name] = State.value(color)
end
Theme.Mode:onChange(function(mode)
	for name, color in Tokens[mode] do
		colors[name]:set(color)
	end
end)

--- Returns the state of a color role. Errors if there is no such role.
function Theme.color(name: string)
	return colors[name] or error(`Unknown theme color {name}`, 2)
end

return Theme
