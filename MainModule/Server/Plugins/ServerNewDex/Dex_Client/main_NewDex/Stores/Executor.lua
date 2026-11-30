--[[
	Runs code on this client or on the server, if CodeExecution is enabled, and remembers it.
]]

local Server = require(script.Parent.Server)

local LIMIT = 50

local Executor = {}
Executor.__index = Executor

--- Creates an executor without history.
function Executor.new()
	return setmetatable({
		--- Whether the user confirmed that they want to run code.
		Confirmed = false,
		_history = {},
		_position = 0,
	}, Executor)
end

--[[
	Runs code in a context. Yields. With a label, such as the name of a saved script, the label is logged instead of
	the code, and the code isn't added to the history of the console.
]]
function Executor:Run(code: string, context: string, label: string?)
	if label then
		print(`> Running {label} on the {string.lower(context)}`)
	else
		if self._history[#self._history] ~= code then
			table.insert(self._history, code)
			if #self._history > LIMIT then
				table.remove(self._history, 1)
			end
		end
		self._position = 0
		print(`> {code}`)
	end
	local ok, result = Server.invoke(if context == "Server" then "Loadstring" else "LoadstringClient", code)
	if not ok or result ~= true then
		local reason = if ok then "It was refused." else string.gsub(tostring(result), "^[%w_%.]+:%d+: ", "")
		warn(`Running code on the {string.lower(context)} failed: {reason}`)
	end
end

--- Starts browsing from the latest code again.
function Executor:StopBrowsing()
	self._position = 0
end

--- Returns code that was run earlier: the one before with a step of 1, or the one after with -1, which is empty
--- after the latest. Returns nil if there is nothing further in that direction.
function Executor:Browse(step: number): string?
	local position = math.clamp(self._position + step, 0, #self._history)
	if position == self._position then
		return nil
	end
	self._position = position
	return self._history[#self._history - self._position + 1] or ""
end

return Executor
