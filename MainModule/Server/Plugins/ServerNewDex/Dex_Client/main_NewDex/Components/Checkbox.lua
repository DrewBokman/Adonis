--[[
	A checkbox bound to a state of true, false, or nil for mixed values.
]]

local Corner = require(script.Parent.Corner)
local New = require(script.Parent.Parent.Core.New)
local State = require(script.Parent.Parent.Core.State)
local Theme = require(script.Parent.Parent.Theme)

--- Options: Value and Disabled states, OnToggled(newValue), and Props applied to the button.
return function(scope, options): TextButton
	local value, disabled = options.Value, options.Disabled or State.value(false)
	local dependencies = { value, disabled, Theme.Mode }

	local props = {
		BackgroundTransparency = 0,
		BackgroundColor3 = State.computed(scope, dependencies, function(checked, isDisabled)
			local role = (checked and (isDisabled and "TextDisabled" or "Accent")) or "Field"
			return Theme.color(role):get()
		end),
		Font = Theme.FontBold,
		Size = UDim2.fromOffset(16, 16),
		Text = State.computed(scope, { value }, function(checked)
			return (checked and "✓") or (checked == nil and "–") or ""
		end),
		TextColor3 = State.computed(scope, dependencies, function(checked)
			return Theme.color(checked and "OnAccent" or "TextMuted"):get()
		end),
		TextSize = Theme.Text.Small,
		On = {
			Activated = function()
				if not disabled:get() then
					options.OnToggled(not value:get())
				end
			end,
		},
	}
	for property, propValue in options.Props or {} do
		props[property] = propValue
	end

	local button = New(scope, "TextButton", props)
	Corner(scope, button, "Small", "Border")
	return button
end
