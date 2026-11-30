--[[
	Shown while Dex loads.
]]

local TweenService = game:GetService("TweenService")

local Corner = require(script.Parent.Parent.Components.Corner)
local Label = require(script.Parent.Parent.Components.Label)
local New = require(script.Parent.Parent.Core.New)
local Theme = require(script.Parent.Parent.Theme)

--- Shows the loading screen in its own scope. Returns a function which sets the status and progress from 0 to 1.
return function(scope, parent: Instance, version: string)
	local gui = New(scope, "ScreenGui", { Name = "Dex_Loading", DisplayOrder = 101000, Parent = parent })
	local panel = New(scope, "Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.color("Surface"),
		BackgroundTransparency = 0,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(320, 128),
		Parent = gui,
	})
	Corner(scope, panel, "Large", "Border")
	Label(scope, {
		Font = Theme.FontBold,
		Position = UDim2.fromOffset(20, 18),
		Size = UDim2.new(1, -40, 0, 30),
		Text = "Dex",
		TextSize = Theme.Text.Display,
		Parent = panel,
	})
	Label(scope, {
		Position = UDim2.fromOffset(20, 50),
		Size = UDim2.new(1, -40, 0, 18),
		Text = `Developed by Moon  ·  {version}`,
		TextColor3 = Theme.color("TextMuted"),
		Parent = panel,
	})
	local status = Label(scope, {
		Position = UDim2.fromOffset(20, 78),
		Size = UDim2.new(1, -40, 0, 18),
		Parent = panel,
	})
	local track = New(scope, "Frame", {
		BackgroundColor3 = Theme.color("Hover"),
		BackgroundTransparency = 0,
		Position = UDim2.fromOffset(20, 104),
		Size = UDim2.new(1, -40, 0, 4),
		Parent = panel,
	})
	Corner(scope, track, "Full")
	local bar = New(scope, "Frame", {
		BackgroundColor3 = Theme.color("Accent"),
		BackgroundTransparency = 0,
		Size = UDim2.fromScale(0, 1),
		Parent = track,
	})
	Corner(scope, bar, "Full")

	return function(text: string, progress: number)
		status.Text = text
		TweenService:Create(bar, Theme.Motion, { Size = UDim2.fromScale(progress, 1) }):Play()
		task.wait() -- Lets it be drawn before the next step
	end
end
