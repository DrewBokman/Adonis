--[[
	Binds the background of a button to its hover and press state.
]]

local Input = require(script.Parent.Parent.Core.Input)
local Motion = require(script.Parent.Parent.Theme.Motion)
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

	local function goal()
		local color = (pressed:get() and press) or (hovered:get() and hover) or base
		return color and color:get()
	end
	local function animate()
		local color = goal()
		if not color then
			Motion.to(button, Motion.Fast, { BackgroundTransparency = 1 }, nil, "Background")
			return
		end
		if button.BackgroundTransparency >= 1 then
			button.BackgroundColor3 = color -- Fades in as this color, rather than from the previous one
		end
		Motion.to(button, Motion.Fast, { BackgroundColor3 = color, BackgroundTransparency = 0 }, nil, "Background")
	end
	local function show()
		local color = goal()
		Motion.set(button, {
			BackgroundColor3 = color or hover:get(),
			BackgroundTransparency = if color then 0 else 1,
		}, "Background")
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
	scope:Add(hovered:onChange(animate))
	scope:Add(pressed:onChange(animate))
	scope:Add(Theme.Mode:observe(show))

	return hovered
end
