--[[
	Selects the parts that are clicked in the game, while the setting is enabled.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

--- Selects clicked parts until the scope is destroyed.
return function(scope, contexts, settings)
	local mouse = Players.LocalPlayer:GetMouse()
	scope:Connect(UserInputService.InputBegan, function(input, processed)
		if
			processed
			or input.UserInputType ~= Enum.UserInputType.MouseButton1
			or not settings.Explorer.ClickToSelect
		then
			return
		end
		local target = mouse.Target
		if target then
			contexts:Select(target)
		end
	end)
end
