--[[
	Dex's settings. They are read when needed rather than copied, since they can be changed at any time.
]]

return {
	Explorer = {
		Sorting = true,
		TeleportToOffset = Vector3.zero,
		ClickToSelect = false,
		AutoUpdateSearch = true,
		PartSelectionBox = true,
		GuiSelectionBox = true,
		CopyPathUseGetChildren = true,
	},
	Properties = {
		MaxConflictCheck = 50,
		ShowDeprecated = false,
		ShowHidden = false,
		NumberRounding = 3,
		ShowAttributes = false,
		MaxAttributes = 50,
	},
}
