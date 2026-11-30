--[[
	The editors of values which can't be edited in a field.
]]

local BrickColorEditor = require(script.BrickColorEditor)
local ColorEditor = require(script.ColorEditor)
local SequenceEditor = require(script.SequenceEditor)

--- Opens the editor of a type with the current value, if known. onApply is called with the new value.
return function(scope, overlay: ScreenGui, typeName: string, value, onApply)
	if typeName == "Color3" then
		ColorEditor(scope, overlay, value, onApply)
	elseif typeName == "BrickColor" then
		BrickColorEditor(scope, overlay, value, onApply)
	else
		SequenceEditor(scope, overlay, typeName == "ColorSequence", value, onApply)
	end
end
