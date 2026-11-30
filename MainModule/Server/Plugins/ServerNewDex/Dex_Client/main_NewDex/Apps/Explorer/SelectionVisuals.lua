--[[
	Outlines the selected parts, models and GUI objects in the game.
]]

local New = require(script.Parent.Parent.Parent.Core.New)
local RunService = game:GetService("RunService")
local Theme = require(script.Parent.Parent.Parent.Theme)

local LIMIT = 200

--- Outlines the selection until the scope is destroyed.
return function(scope, parent: Instance, selection, settings)
	local gui = New(scope, "ScreenGui", { Name = "Dex_SelectionVisuals", DisplayOrder = 101000, Parent = parent })
	local visuals = scope:Child()

	scope:Add(selection.Items:onChange(function(items)
		visuals:Clear()
		for index = 1, math.min(#items, LIMIT) do
			local instance = items[index]
			if typeof(instance) ~= "Instance" then
				instance = instance.Instance
			end
			if not instance then
				continue -- Only exists on the server
			elseif instance:IsA("GuiObject") and settings.Explorer.GuiSelectionBox then
				local outline = New(visuals, "Frame", { Parent = gui }, {
					New(visuals, "UIStroke", { Color = Theme.color("Accent"), Thickness = 1 }),
				})
				visuals:Connect(RunService.RenderStepped, function()
					outline.Position = UDim2.fromOffset(instance.AbsolutePosition.X, instance.AbsolutePosition.Y)
					outline.Size = UDim2.fromOffset(instance.AbsoluteSize.X, instance.AbsoluteSize.Y)
				end)
			elseif
				instance:IsA("PVInstance")
				and not instance:IsA("WorldRoot")
				and not instance:IsA("Terrain")
				and settings.Explorer.PartSelectionBox
			then
				New(visuals, "SelectionBox", {
					Adornee = instance,
					Color3 = Theme.color("Accent"),
					LineThickness = 0.03,
					Parent = gui,
				})
			end
		end
	end))
end
