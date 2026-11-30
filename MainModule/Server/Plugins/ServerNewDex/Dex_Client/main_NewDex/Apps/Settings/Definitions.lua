--[[
	The settings that can be changed, in the order they are shown.
]]

return {
	{
		Category = "Explorer",
		Settings = {
			{ Name = "Sorting", Text = "Sort instances", Type = "boolean" },
			{ Name = "AutoUpdateSearch", Text = "Keep search results up to date", Type = "boolean" },
			{ Name = "ClickToSelect", Text = "Select parts by clicking them", Type = "boolean" },
			{ Name = "PartSelectionBox", Text = "Outline selected parts", Type = "boolean" },
			{ Name = "GuiSelectionBox", Text = "Outline selected UI", Type = "boolean" },
			{ Name = "CopyPathUseGetChildren", Text = "Paths by index if names repeat", Type = "boolean" },
			{ Name = "TeleportToOffset", Text = "Teleport offset", Type = "Vector3" },
		},
	},
	{
		Category = "Properties",
		Settings = {
			{ Name = "ShowAttributes", Text = "Show attributes", Type = "boolean" },
			{ Name = "ShowDeprecated", Text = "Show deprecated properties", Type = "boolean" },
			{ Name = "ShowHidden", Text = "Show hidden properties", Type = "boolean" },
			{ Name = "NumberRounding", Text = "Decimals shown", Type = "number", Min = 0, Max = 10 },
			{ Name = "MaxConflictCheck", Text = "Instances compared", Type = "number", Min = 1, Max = 500 },
			{ Name = "MaxAttributes", Text = "Attributes shown", Type = "number", Min = 1, Max = 500 },
		},
	},
}
