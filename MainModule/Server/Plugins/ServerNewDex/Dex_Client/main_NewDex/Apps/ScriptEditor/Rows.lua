--[[
	Rows of the script editor's lists: saved scripts, and problems with the code.
]]

local Corner = require(script.Parent.Parent.Parent.Components.Corner)
local IconButton = require(script.Parent.Parent.Parent.Components.IconButton)
local Interaction = require(script.Parent.Parent.Parent.Components.Interaction)
local Label = require(script.Parent.Parent.Parent.Components.Label)
local New = require(script.Parent.Parent.Parent.Core.New)
local Theme = require(script.Parent.Parent.Parent.Theme)

local SEVERITY_COLORS = { Error = "Danger", Warning = "Warning", Info = "Info" }
local SEVERITY_SYMBOLS = { Error = "●", Warning = "▲", Info = "ℹ" }

local Rows = {}

--- A saved script. Context: Current (a state of { Name }), OnOpened(entry) and OnRun(entry).
function Rows.Script(scope, item, container, context)
	local button = New(scope, "TextButton", {
		Size = UDim2.new(1, 0, 1, -2),
		Parent = container,
		On = {
			Activated = function()
				context.OnOpened(item:get())
			end,
		},
	})
	Corner(scope, button, "Small")
	Interaction(scope, button)
	-- Marks the script being edited, apart from the button's own hover colors
	local highlight = New(scope, "Frame", {
		BackgroundColor3 = Theme.color("Selected"),
		BackgroundTransparency = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 0,
		Parent = button,
	})
	Corner(scope, highlight, "Small")
	local name = Label(scope, {
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -40, 1, 0),
		Parent = button,
	})
	IconButton(scope, {
		OnActivated = function()
			context.OnRun(item:get())
		end,
		Props = {
			Position = UDim2.new(1, -26, 0, 1),
			Size = UDim2.fromOffset(22, 22),
			Text = "▶",
			Parent = button,
		},
	})

	local function paint()
		local entry = item:get()
		if entry then
			name.Text = entry.Name
			highlight.Visible = context.Current:get().Name == entry.Name
		end
	end
	scope:Add(item:onChange(paint))
	scope:Add(context.Current:onChange(paint))
end

--- A problem with the code. Context: OnSelected(problem).
function Rows.Problem(scope, item, container, context)
	local button = New(scope, "TextButton", {
		Size = UDim2.fromScale(1, 1),
		Parent = container,
		On = {
			Activated = function()
				context.OnSelected(item:get())
			end,
		},
	})
	Interaction(scope, button)
	local symbol = Label(scope, {
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(0, 14, 1, 0),
		TextSize = Theme.Text.Small,
		Parent = button,
	})
	local place = Label(scope, {
		Font = Enum.Font.Code,
		Position = UDim2.fromOffset(24, 0),
		Size = UDim2.new(0, 70, 1, 0),
		TextColor3 = Theme.color("TextDisabled"),
		TextSize = Theme.Text.Small,
		Parent = button,
	})
	local message = Label(scope, {
		Position = UDim2.fromOffset(96, 0),
		Size = UDim2.new(1, -104, 1, 0),
		TextSize = Theme.Text.Small,
		Parent = button,
	})

	local function paint()
		local problem = item:get()
		if problem then
			symbol.Text = SEVERITY_SYMBOLS[problem.Severity] or "•"
			symbol.TextColor3 = Theme.color(SEVERITY_COLORS[problem.Severity] or "Info"):get()
			place.Text = `{problem.Line}:{problem.Column}`
			message.Text = if problem.FromCompiler then `{problem.Message} (compiler)` else problem.Message
		end
	end
	scope:Add(item:onChange(paint))
	scope:Add(Theme.Mode:onChange(paint))
end

return Rows
