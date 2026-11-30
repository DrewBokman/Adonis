--[[
	Binds the background of a button to its hover and press state.
]]

local Input = require(script.Parent.Parent.Core.Input)
local State = require(script.Parent.Parent.Core.State)
local Theme = require(script.Parent.Parent.Theme)

--[[
	Options may name the Base color role, which is transparent if omitted, and the Hover and Press roles.
	Returns a state which is true while the button is hovered.
]]
return function(scope, button: GuiButton, options)
	options = options or {}
	local hovered, pressed = State.value(false), State.value(false)
	local base = options.Base and Theme.color(options.Base)
	local hover = Theme.color(options.Hover or "Hover")
	local press = Theme.color(options.Press or "Press")

	local function update()
		local color = (pressed:get() and press) or (hovered:get() and hover) or base
		button.BackgroundTransparency = color and 0 or 1
		if color then
			button.BackgroundColor3 = color:get()
		end
	end

	scope:Connect(button.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			hovered:set(true)
		elseif Input.isPrimary(input) then
			pressed:set(true)
		end
	end)
	scope:Connect(button.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			hovered:set(false)
			pressed:set(false)
		elseif Input.isPrimary(input) then
			pressed:set(false)
		end
	end)
	scope:Add(hovered:onChange(update))
	scope:Add(pressed:onChange(update))
	scope:Add(Theme.Mode:observe(update))

	return hovered
end
