--[[
	Every animation of Dex. Nothing moves if the player prefers reduced motion or turned animations off, in which
	case the result is shown at once.

	Rows of lists are reused for other items while scrolling, so they may only be animated in response to the user.
]]

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local State = require(script.Parent.Parent.Core.State)

local Out, Quad, Quart = Enum.EasingDirection.Out, Enum.EasingStyle.Quad, Enum.EasingStyle.Quart

local Motion = {
	--- Whether the user wants animations.
	Enabled = State.value(true),
	Fast = TweenInfo.new(0.1, Quad, Out), -- Hover and press
	Normal = TweenInfo.new(0.18, Quart, Out), -- Controls, menus and dialogs
	Slow = TweenInfo.new(0.26, Quart, Out), -- Windows
}

local running = setmetatable({}, { __mode = "k" }) -- [object][channel] = tween

--- Returns whether anything is animated.
function Motion.isActive(): boolean
	return Motion.Enabled:get() and not GuiService.ReducedMotionEnabled
end

--- Stops the animation of an object, leaving it as it is.
function Motion.stop(object: Instance, channel: string?)
	local tweens = running[object]
	local tween = tweens and tweens[channel or "Main"]
	if tween then
		tweens[channel or "Main"] = nil
		tween:Cancel()
	end
end

--- Changes properties at once, so that an animation in progress doesn't override them.
function Motion.set(object: Instance, properties, channel: string?)
	Motion.stop(object, channel)
	for property, value in properties do
		(object :: any)[property] = value
	end
end

--[[
	Animates properties, replacing the object's previous animation. Objects can have several at once in separate
	channels. onDone is called once the animation ends, unless it was replaced.
]]
function Motion.to(object: Instance, info: TweenInfo, properties, onDone: (() -> ())?, channel: string?)
	local key = channel or "Main"
	if not Motion.isActive() then
		Motion.set(object, properties, key)
		if onDone then
			onDone()
		end
		return
	end

	Motion.stop(object, key)
	local tween = TweenService:Create(object, info, properties)
	running[object] = running[object] or {}
	running[object][key] = tween
	tween.Completed:Once(function(state)
		local tweens = running[object]
		if tweens and tweens[key] == tween then
			tweens[key] = nil
			if onDone and state == Enum.PlaybackState.Completed then
				onDone()
			end
		end
		tween:Destroy()
	end)
	tween:Play()
end

--- Grows an object to its full size, given its UIScale.
function Motion.popIn(scale: UIScale, from: number?, info: TweenInfo?)
	Motion.set(scale, { Scale = if Motion.isActive() then from or 0.94 else 1 })
	Motion.to(scale, info or Motion.Normal, { Scale = 1 })
end

return Motion
