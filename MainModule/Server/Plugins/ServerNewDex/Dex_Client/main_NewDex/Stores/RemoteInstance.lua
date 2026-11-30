--[[
	An instance as the server sees it. It offers what Dex uses of an Instance, but describes one which may not
	exist on this client. There is only one RemoteInstance per instance, so they can be compared.
]]

local RemoteInstance = {}
RemoteInstance.__index = RemoteInstance

local registry = {}
local classes = {}

RemoteInstance.__tostring = function(self)
	return self.Name
end

--- Sets the classes that IsA refers to.
function RemoteInstance.setClasses(apiClasses)
	classes = apiClasses
end

--- Forgets every instance, because the server did.
function RemoteInstance.reset()
	registry = {}
end

--- Returns the known instance with an id.
function RemoteInstance.byId(id: number)
	return registry[id]
end

--- Creates the game itself, which contains everything else.
function RemoteInstance.root(id: number)
	local root = setmetatable({ Id = id, Name = "game", ClassName = "DataModel", HasChildren = true }, RemoteInstance)
	registry[id] = root
	return root
end

--- Returns the instance of a description received from the server, updated to match it.
function RemoteInstance.from(description)
	local id = description[1]
	local self = registry[id]
	if not self then
		self = setmetatable({ Id = id }, RemoteInstance)
		registry[id] = self
	end
	self.Name = description[2]
	self.ClassName = description[3]
	self.HasChildren = description[4]
	self.Parent = registry[description[5]]
	self.Enabled = description[6]
	self.Instance = description[7] -- nil unless it's replicated to this client
	return self
end

--- Returns the last instance of a chain of descriptions that starts below the game.
function RemoteInstance.fromChain(chain)
	local last
	for _, description in chain do
		last = RemoteInstance.from(description)
	end
	return last
end

--- Returns whether a value is a RemoteInstance.
function RemoteInstance.is(value): boolean
	return type(value) == "table" and getmetatable(value) == RemoteInstance
end

--- Returns whether the instance is of a class or one that inherits from it.
function RemoteInstance:IsA(className: string): boolean
	local class = classes[self.ClassName]
	while class do
		if class.Name == className then
			return true
		end
		class = class.Superclass
	end
	return false
end

--- Returns the names of the instance and its ancestors.
function RemoteInstance:GetFullName(): string
	local names, current = {}, self
	while current and current.ClassName ~= "DataModel" do
		table.insert(names, 1, current.Name)
		current = current.Parent
	end
	return table.concat(names, ".")
end

return RemoteInstance
