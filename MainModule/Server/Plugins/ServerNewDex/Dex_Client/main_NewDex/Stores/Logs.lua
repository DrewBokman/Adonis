--[[
	What was logged on this client and on the server. Entries are arrays by context and are replaced on every
	change, at most ten times per second. A message with several lines has an entry for each.
]]

local LogService = game:GetService("LogService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Batch = require(script.Parent.Parent.Core.Batch)
local Server = require(script.Parent.Server)
local State = require(script.Parent.Parent.Core.State)

local LIMIT = 2000
local LINE_LIMIT = 100 -- Lines shown of a single message
local UPDATE_INTERVAL = 0.1

local Logs = {}
Logs.__index = Logs

--- Starts collecting messages, until the scope is destroyed.
function Logs.new(scope)
	local self = setmetatable({
		Client = State.value({}),
		Server = State.value({}),
		_changed = {}, -- Set of contexts that aren't up to date
		_entries = { Client = {}, Server = {} },
	}, Logs)

	self._update = Batch(scope, UPDATE_INTERVAL, function()
		for context in self._changed do
			local entries = self._entries[context]
			-- Trimmed here rather than for every message, as there can be many at once
			if #entries > LIMIT then
				entries = table.move(entries, #entries - LIMIT + 1, #entries, 1, {})
				self._entries[context] = entries
			end
			(self :: any)[context]:set(table.clone(entries))
		end
		table.clear(self._changed)
	end)

	for _, log in LogService:GetLogHistory() do
		self:_add("Client", log.message, log.messageType, log.timestamp)
	end
	scope:Connect(LogService.MessageOut, function(message, messageType)
		self:_add("Client", message, messageType, os.time())
	end)

	task.spawn(function()
		local pending, loaded = {}, false
		local event = ReplicatedStorage:WaitForChild("NewDex_LogEvent")
		if scope:IsDestroyed() then
			return
		end
		scope:Connect((event :: RemoteEvent).OnClientEvent, function(log)
			if loaded then
				self:_add("Server", log.message, log.messageType, log.timestamp)
			else
				table.insert(pending, log)
			end
		end)
		local ok, history = Server.invoke("GetServerLogHistory")
		history = if ok and type(history) == "table" then history else {}
		local known = {}
		for _, log in history do
			known[`{log.timestamp} {log.message}`] = true
			self:_add("Server", log.message, log.messageType, log.timestamp)
		end
		loaded = true
		for _, log in pending do
			-- What was logged meanwhile may be part of the history already
			if not known[`{log.timestamp} {log.message}`] then
				self:_add("Server", log.message, log.messageType, log.timestamp)
			end
		end
	end)
	return self
end

function Logs:_add(context, message, messageType, timestamp)
	local entries = self._entries[context]
	local time = os.date("%H:%M:%S", timestamp)
	for index, text in string.split(string.gsub(message, "\r", ""), "\n") do
		if index > LINE_LIMIT then
			break
		end
		table.insert(entries, {
			Message = message,
			Text = text,
			Time = if index == 1 then time else "",
			Type = messageType,
		})
	end
	self._changed[context] = true
	self._update()
end

--- Removes everything that was logged in a context.
function Logs:Clear(context: string)
	self._entries[context] = {}
	self._changed[context] = true
	self._update()
end

return Logs
