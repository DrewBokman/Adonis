--[[
	Scripts the user saved to run later. The server keeps them in memory until the player leaves, so they are
	there again if Dex is reopened in the same server, but not in other servers.
]]

local Server = require(script.Parent.Server)
local State = require(script.Parent.Parent.Core.State)

local Scripts = {}
Scripts.__index = Scripts

--- Creates the store. Nothing is loaded until Load is called.
function Scripts.new()
	return setmetatable({
		--- A state of the saved scripts as an array of { Name, Source }, sorted by name.
		List = State.value({}),
		--- A state of whether the list was received from the server.
		Loaded = State.value(false),
		_loading = false,
	}, Scripts)
end

local function sorted(list)
	table.sort(list, function(a, b)
		return string.lower(a.Name) < string.lower(b.Name)
	end)
	return list
end

local function failure(ok, result): string?
	if ok and result == true then
		return nil
	end
	local reason = if ok then tostring(result) else string.gsub(tostring(result), "^[%w_%.]+:%d+: ", "")
	return reason
end

--- Receives the saved scripts, once. Yields.
function Scripts:Load()
	if self._loading or self.Loaded:get() then
		return
	end
	self._loading = true
	local ok, result = Server.invoke("ListScripts")
	self._loading = false
	if ok and type(result) == "table" then
		local list = {}
		for _, entry in result do
			if type(entry) == "table" and type(entry.Name) == "string" and type(entry.Source) == "string" then
				table.insert(list, { Name = entry.Name, Source = entry.Source })
			end
		end
		self.List:set(sorted(list))
		self.Loaded:set(true)
	else
		warn(`Dex couldn't load your saved scripts: {failure(ok, result)}`)
	end
end

--- Returns a saved script by name, or nil.
function Scripts:Get(name: string)
	for _, entry in self.List:get() do
		if entry.Name == name then
			return entry
		end
	end
	return nil
end

--- Saves a script, replacing one with the same name. Yields. Returns an error message if it failed.
function Scripts:Save(name: string, source: string): string?
	local problem = failure(Server.invoke("SaveScript", name, source))
	if problem then
		return problem
	end
	local list = {}
	for _, entry in self.List:get() do
		if entry.Name ~= name then
			table.insert(list, entry)
		end
	end
	table.insert(list, { Name = name, Source = source })
	self.List:set(sorted(list))
	return nil
end

--- Renames a script. Yields. Returns an error message if it failed.
function Scripts:Rename(name: string, newName: string): string?
	local problem = failure(Server.invoke("RenameScript", name, newName))
	if problem then
		return problem
	end
	local list = {}
	for _, entry in self.List:get() do
		table.insert(list, if entry.Name == name then { Name = newName, Source = entry.Source } else entry)
	end
	self.List:set(sorted(list))
	return nil
end

--- Deletes a script. Yields. Returns an error message if it failed.
function Scripts:Delete(name: string): string?
	local problem = failure(Server.invoke("DeleteScript", name))
	if problem then
		return problem
	end
	local list = {}
	for _, entry in self.List:get() do
		if entry.Name ~= name then
			table.insert(list, entry)
		end
	end
	self.List:set(list)
	return nil
end

return Scripts
