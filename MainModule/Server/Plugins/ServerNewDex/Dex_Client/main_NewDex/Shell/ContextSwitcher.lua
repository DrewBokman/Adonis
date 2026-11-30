--[[
	Shows an app either for what this client sees or for what the server sees.
]]

local Label = require(script.Parent.Parent.Components.Label)
local New = require(script.Parent.Parent.Core.New)
local SegmentedControl = require(script.Parent.Parent.Components.SegmentedControl)
local Theme = require(script.Parent.Parent.Theme)

local HEIGHT = 34

--[[
	Fills a window. Options: Context (a state of "Client" or "Server"), OnSelected(name), and Build(scope, content,
	name), which is called again whenever the context changes. Without OnSelected the context is only displayed.
]]
return function(scope, content: Frame, options)
	local top = 0
	if options.OnSelected then
		top = HEIGHT
		SegmentedControl(scope, {
			Choices = { "Client", "Server" },
			Value = options.Context,
			OnSelected = options.OnSelected,
			Props = {
				Position = UDim2.fromOffset(8, 2),
				Size = UDim2.new(1, -16, 0, HEIGHT - 8),
				Parent = content,
			},
		})
	end

	local body = New(scope, "Frame", {
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.new(1, 0, 1, -top),
		Parent = content,
	})
	local current
	scope:Add(options.Context:observe(function(name)
		if current then
			current:Destroy()
		end
		current = scope:Child()
		-- A frame of its own, so that everything the app adds is removed along with it
		local frame = New(current, "Frame", { Size = UDim2.fromScale(1, 1), Parent = body })
		options.Build(current, frame, name)
		if not options.OnSelected and name == "Server" then
			Label(current, {
				Position = UDim2.new(0, 8, 1, -20),
				Size = UDim2.fromOffset(52, 16),
				Text = "Server",
				TextColor3 = Theme.color("Accent"),
				TextSize = Theme.Text.Small,
				ZIndex = 5,
				Parent = frame,
			})
		end
	end))
end
