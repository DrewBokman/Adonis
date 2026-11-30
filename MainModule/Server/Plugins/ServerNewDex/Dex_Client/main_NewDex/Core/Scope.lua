--[[
	Owns instances, connections, threads and nested scopes, and cleans all of them up together.
	Every component receives the scope it lives in, so destroying a scope removes its whole subtree.
]]

local Scope = {}
Scope.__index = Scope

local function cleanup(object)
	local kind = typeof(object)
	if kind == "function" then
		object()
	elseif kind == "RBXScriptConnection" then
		object:Disconnect()
	elseif kind == "thread" then
		pcall(task.cancel, object)
	else
		object:Destroy() -- An instance or another scope
	end
end

--- Creates a scope without a parent.
function Scope.new()
	return setmetatable({ _objects = {}, _destroyed = false }, Scope)
end

--- Adds an object to clean up and returns it. Objects added to a destroyed scope are cleaned up immediately.
function Scope:Add(object)
	if self._destroyed then
		cleanup(object)
	else
		self._objects[object] = true
	end
	return object
end

--- Connects to an event for as long as the scope exists.
function Scope:Connect(event, handler)
	return self:Add(event:Connect(handler))
end

--- Creates a scope which is destroyed along with this one, or earlier by destroying it directly.
function Scope:Child()
	local child = Scope.new()
	child._parent = self
	return self:Add(child)
end

--- Returns whether the scope has been destroyed.
function Scope:IsDestroyed(): boolean
	return self._destroyed
end

--- Cleans up everything in the scope but keeps it usable.
function Scope:Clear()
	local objects = self._objects
	self._objects = {}
	for object in objects do
		if typeof(object) == "table" then
			object._parent = nil
		end
		cleanup(object)
	end
end

--- Cleans up everything in the scope permanently.
function Scope:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	local parent = self._parent
	if parent then
		parent._objects[self] = nil
	end
	self:Clear()
end

return Scope
