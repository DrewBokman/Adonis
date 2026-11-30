--[[
	A row of choices of which one is selected.
]]

local Corner = require(script.Parent.Corner)
local New = require(script.Parent.Parent.Core.New)
local State = require(script.Parent.Parent.Core.State)
local Theme = require(script.Parent.Parent.Theme)

--- Options: Choices, Value (a state), OnSelected(choice), and Props applied to the container.
return function(scope, options): Frame
	local container = New(scope, "Frame", {
		BackgroundColor3 = Theme.color("Field"),
		BackgroundTransparency = 0,
	})
	for property, value in options.Props or {} do
		(container :: any)[property] = value
	end
	Corner(scope, container, "Medium", "BorderSubtle")

	local width = 1 / #options.Choices
	for index, choice in options.Choices do
		local button = New(scope, "TextButton", {
			BackgroundColor3 = Theme.color("Accent"),
			BackgroundTransparency = State.computed(scope, { options.Value }, function(value)
				return if value == choice then 0 else 1
			end),
			Font = Theme.FontBold,
			Position = UDim2.new(width * (index - 1), 2, 0, 2),
			Size = UDim2.new(width, -4, 1, -4),
			Text = choice,
			TextColor3 = State.computed(scope, { options.Value, Theme.Mode }, function(value)
				return Theme.color(if value == choice then "OnAccent" else "TextMuted"):get()
			end),
			TextSize = Theme.Text.Small,
			Parent = container,
			On = {
				Activated = function()
					options.OnSelected(choice)
				end,
			},
		})
		Corner(scope, button, "Small")
	end
	return container
end
