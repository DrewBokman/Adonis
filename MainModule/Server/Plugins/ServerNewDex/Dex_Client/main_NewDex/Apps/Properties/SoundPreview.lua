--[[
	Plays the asset of a Sound or AudioPlayer without affecting the instance itself. One is played at a time.
	The state is kept here rather than in rows, as they are reused for other properties while scrolling.
]]

local New = require(script.Parent.Parent.Parent.Core.New)
local State = require(script.Parent.Parent.Parent.Core.State)

local SoundPreview = {}
SoundPreview.__index = SoundPreview

--- Creates a preview for what is selected. The sound is stopped once its instance isn't selected any more.
function SoundPreview.new(scope, parent: Instance, properties, selection)
	local self = setmetatable({
		--- The instance whose sound is playing, or nil.
		Playing = State.value(nil),
		_properties = properties,
		_loaded = nil,
		_sound = New(scope, "Sound", { Name = "Dex_SoundPreview", Parent = parent }),
	}, SoundPreview)

	scope:Connect(self._sound.Ended, function()
		self._sound.TimePosition = 0
		self.Playing:set(nil)
	end)
	scope:Add(selection.Items:onChange(function(items)
		if self._loaded and not table.find(items, self._loaded) then
			self._loaded = nil
			self._sound:Stop()
			self.Playing:set(nil)
		end
	end))
	return self
end

-- Prepares the sound of an instance, keeping its position if it's still the same
function SoundPreview:_load(instance)
	local sound, properties = self._sound, self._properties
	local isSound = instance:IsA("Sound")
	local id = properties:Get(instance, if isSound then "SoundId" else "Asset") or ""
	if self._loaded ~= instance or sound.SoundId ~= id then
		sound:Stop()
		sound.SoundId = id
		sound.TimePosition = 0
		self._loaded = instance
	end
	sound.PlaybackSpeed = properties:Get(instance, "PlaybackSpeed") or 1
	sound.Volume = properties:Get(instance, "Volume") or 0.5

	-- Includes its effects, if this client has them
	for _, effect in sound:GetChildren() do
		effect:Destroy()
	end
	local localInstance = if typeof(instance) == "Instance" then instance else instance.Instance
	if localInstance then
		for _, effect in localInstance:GetChildren() do
			local copy = effect:IsA("SoundEffect") and effect:Clone()
			if copy then
				copy.Parent = sound
			end
		end
	end
end

--- Plays the sound of an instance, or pauses it if it's playing.
function SoundPreview:Toggle(instance)
	if self.Playing:get() == instance then
		self._sound:Pause()
		self.Playing:set(nil)
		return
	end
	self:_load(instance)
	self._sound:Resume()
	self.Playing:set(instance)
end

--- Moves to a position from 0 to 1 within the sound of an instance.
function SoundPreview:Seek(instance, position: number)
	self:_load(instance)
	self._sound.TimePosition = math.clamp(position, 0, 1) * self._sound.TimeLength
end

--- Returns the position within the sound of an instance from 0 to 1, and its length in seconds, or 0 if unknown.
function SoundPreview:GetProgress(instance): (number, number)
	local length = self._sound.TimeLength
	if self._loaded ~= instance or length <= 0 then
		return 0, 0
	end
	return math.clamp(self._sound.TimePosition / length, 0, 1), length
end

return SoundPreview
