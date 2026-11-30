--[[
	Plays the asset of a Sound or AudioPlayer without affecting the instance itself.
]]

local Icon = require(script.Parent.Parent.Parent.Components.Icon)
local New = require(script.Parent.Parent.Parent.Core.New)

--- Returns a function which plays the sound of an instance, or stops if it is playing.
return function(scope, parent: Instance)
	local sound = New(scope, "Sound", { Name = "Dex_SoundPreview", Parent = parent })
	local currentIcon

	local function showStopped()
		if currentIcon then
			Icon.setMisc(currentIcon, "Play")
			currentIcon = nil
		end
	end
	scope:Connect(sound.Ended, showStopped)

	return function(row, icon: ImageLabel)
		local instance = row.Objects[1]
		instance = if typeof(instance) == "Instance" then instance else instance and instance.Instance
		local wasPlaying = sound.Playing
		sound:Stop()
		showStopped()
		if wasPlaying or not instance then
			return
		end
		if instance:IsA("Sound") then
			sound.SoundId = instance.SoundId
			sound.PlaybackSpeed = instance.PlaybackSpeed
			sound.Volume = instance.Volume
		else
			sound.SoundId = (instance :: any).Asset
			sound.PlaybackSpeed, sound.Volume = 1, 0.5
		end
		currentIcon = icon
		Icon.setMisc(icon, "Pause")
		sound:Play()
	end
end
