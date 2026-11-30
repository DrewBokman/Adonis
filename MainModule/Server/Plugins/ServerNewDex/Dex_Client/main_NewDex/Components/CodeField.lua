--[[
	A single line field for code, with its syntax colored.
]]

local Corner = require(script.Parent.Corner)
local Highlighter = require(script.Parent.Parent.Core.Highlighter)
local New = require(script.Parent.Parent.Core.New)
local State = require(script.Parent.Parent.Core.State)
local Theme = require(script.Parent.Parent.Theme)

local COLORS = { "Keyword", "Global", "Call", "String", "Number", "Comment" }

--- Options: Text (a state), Placeholder, OnSubmit, and Props applied to the container. Returns it and its TextBox.
return function(scope, options)
	local text = options.Text
	local container = New(scope, "Frame", { BackgroundColor3 = Theme.color("Field"), BackgroundTransparency = 0 })
	for property, value in options.Props or {} do
		(container :: any)[property] = value
	end
	Corner(scope, container, "Medium", "BorderSubtle")

	local scroller = New(scope, "ScrollingFrame", {
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		Position = UDim2.fromOffset(8, 0),
		ScrollBarThickness = 0,
		ScrollingDirection = Enum.ScrollingDirection.X,
		Size = UDim2.new(1, -16, 1, 0),
		Parent = container,
	})
	local highlighted = New(scope, "TextLabel", {
		AutomaticSize = Enum.AutomaticSize.X,
		Font = Enum.Font.Code,
		RichText = true,
		Size = UDim2.fromScale(0, 1),
		TextColor3 = Theme.color("Text"),
		TextSize = Theme.Text.Body,
		Parent = scroller,
	})
	local box = New(scope, "TextBox", {
		AutomaticSize = Enum.AutomaticSize.X,
		Font = Enum.Font.Code,
		PlaceholderColor3 = Theme.color("TextDisabled"),
		PlaceholderText = options.Placeholder,
		Size = UDim2.fromScale(1, 1),
		TextColor3 = Theme.color("Text"),
		TextSize = Theme.Text.Body,
		ZIndex = 2,
		Parent = scroller,
	})

	local function update()
		local colors = {}
		for _, kind in COLORS do
			colors[kind] = Theme.color(`Code{kind}`):get():ToHex()
		end
		highlighted.Text = Highlighter.format(text:get(), colors)
		-- Only the caret and placeholder are shown of the text box itself
		box.TextTransparency = if text:get() == "" then 0 else 1
	end
	scope:Connect(box:GetPropertyChangedSignal("Text"), function()
		local line = string.gsub(box.Text, "[\r\n]+", " ")
		if line ~= box.Text then
			box.Text = line
		end
		text:set(line)
	end)
	scope:Add(text:onChange(function(value)
		if box.Text ~= value then
			box.Text = value
		end
		update()
	end))
	scope:Add(Theme.Mode:observe(update))
	scope:Connect(box:GetPropertyChangedSignal("CursorPosition"), function()
		-- Keeps the caret in view, given that every character is equally wide
		if box.CursorPosition > 0 and #box.Text > 0 then
			local x = (box.CursorPosition - 1) * highlighted.TextBounds.X / #box.Text
			local left, width = scroller.CanvasPosition.X, scroller.AbsoluteWindowSize.X
			if x < left then
				scroller.CanvasPosition = Vector2.new(x, 0)
			elseif x > left + width - 4 then
				scroller.CanvasPosition = Vector2.new(x - width + 4, 0)
			end
		end
	end)
	scope:Connect(box.FocusLost, function(enterPressed)
		if enterPressed then
			options.OnSubmit()
		end
	end)
	return container, box
end
