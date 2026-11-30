--[[
	A field for a number bound to a state, with a label before it.
]]

local Label = require(script.Parent.Label)
local New = require(script.Parent.Parent.Core.New)
local TextField = require(script.Parent.TextField)
local Theme = require(script.Parent.Parent.Theme)

--- Options: Label, LabelWidth, Value (a state of a number), Decimals, OnChanged(number), and Props of the container.
return function(scope, options): Frame
	local container = New(scope, "Frame", options.Props)
	local width = options.LabelWidth or 16
	Label(scope, {
		Size = UDim2.new(0, width, 1, 0),
		Text = options.Label,
		TextColor3 = Theme.color("TextMuted"),
		TextSize = Theme.Text.Small,
		Parent = container,
	})
	local box
	local shownText = ""
	local function show()
		local text = string.format(`%.{options.Decimals or 0}f`, options.Value:get())
		if string.find(text, ".", 1, true) then
			text = string.gsub(string.gsub(text, "0+$", ""), "%.$", "")
		end
		shownText = text
		box.Text = text
	end
	local _
	_, box = TextField(scope, {
		Props = {
			Position = UDim2.fromOffset(width + 4, 0),
			Size = UDim2.new(1, -width - 4, 1, 0),
			Parent = container,
		},
		OnSubmit = function(text)
			-- The text can be less precise than the value, so it only counts if it was edited
			local number = if text ~= shownText then tonumber(text) else nil
			if number and number == number and math.abs(number) < math.huge then
				options.OnChanged(number)
			end
			show()
		end,
	})
	scope:Add(options.Value:observe(function()
		if not box:IsFocused() then
			show()
		end
	end))
	return container
end
