--[[
	A minimal signal whose handlers may safely disconnect while it fires.
]]

local Signal = {}
Signal.__index = Signal

--- Creates a signal without handlers.
function Signal.new()
	return setmetatable({ _handlers = {} }, Signal)
end

--- Calls the handler on every fire. Returns a function which disconnects it.
function Signal:Connect(handler: (...any) -> ())
	local key = {}
	self._handlers[key] = handler
	return function()
		self._handlers[key] = nil
	end
end

--- Calls every connected handler. An erroring handler doesn't prevent the others from running.
function Signal:Fire(...)
	for key, handler in table.clone(self._handlers) do
		if self._handlers[key] then
			task.spawn(handler, ...)
		end
	end
end

return Signal
