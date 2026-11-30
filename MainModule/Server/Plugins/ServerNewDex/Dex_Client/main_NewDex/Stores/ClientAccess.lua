--[[
	How Properties reaches instances on this client. Changes are made here and on the server.
]]

local ClientAccess = {}

--- Calls back once everything about the instances can be read, which is at once.
function ClientAccess.prepare(_items, callback)
	callback()
end

--- Reads a property. Returns whether that succeeded, followed by its value.
function ClientAccess.read(object, name: string): (boolean, any)
	return pcall(function()
		return object[name]
	end)
end

--- Returns an attribute.
function ClientAccess.attribute(object, name: string)
	return object:GetAttribute(name)
end

--- Returns every attribute.
function ClientAccess.attributes(object)
	return object:GetAttributes()
end

--- Returns every tag.
function ClientAccess.tags(object)
	return object:GetTags()
end

--- Calls back when a property or attribute may have changed.
function ClientAccess.observe(scope, object, name: string, isAttribute: boolean, callback)
	local ok, event = pcall(function()
		if isAttribute then
			return object:GetAttributeChangedSignal(name)
		end
		return object:GetPropertyChangedSignal(name)
	end)
	if ok then
		scope:Connect(event, callback)
	end
end

--- Calls back with the name of any attribute that changed.
function ClientAccess.observeAttributes(scope, object, callback)
	scope:Connect(object.AttributeChanged, callback)
end

--- Makes a change on this client. It may fail, because the instance may only allow it on the server.
function ClientAccess.change(callback)
	pcall(callback)
end

return ClientAccess
