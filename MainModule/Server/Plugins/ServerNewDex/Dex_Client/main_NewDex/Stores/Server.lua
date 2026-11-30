--[[
	Client side of NewDex_Event, which performs actions on the server. The server decides what is allowed.
	RemoteInstances can be given and are returned like instances are.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteInstance = require(script.Parent.RemoteInstance)

local event = ReplicatedStorage:WaitForChild("NewDex_Event") :: RemoteFunction

local Server = {}

local function decode(value)
	if type(value) ~= "table" then
		return value
	elseif value.DexChain then
		return RemoteInstance.fromChain(value.DexChain)
	end
	local decoded = {}
	for key, item in value do
		decoded[key] = if type(item) == "table" and item.DexChain then RemoteInstance.fromChain(item.DexChain) else item
	end
	return decoded
end

--- Performs an action and waits for it. Returns whether it succeeded, followed by its result or the error.
function Server.invoke(action: string, ...: any): (boolean, any)
	local count = select("#", ...)
	local arguments, hasReference = { ... }, false
	for index = 1, count do
		if RemoteInstance.is(arguments[index]) then
			arguments[index] = { DexRef = arguments[index].Id }
			hasReference = true
		end
	end
	local ok, result = pcall(event.InvokeServer, event, action, table.unpack(arguments, 1, count))
	return ok, if ok and hasReference then decode(result) else result
end

--- Asks about the game as the server sees it, like invoke.
function Server.request(name: string, ...: any): (boolean, any)
	return pcall(event.InvokeServer, event, "ServerContext", name, ...)
end

return Server
