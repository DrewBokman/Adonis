--[[
	The selected instances. Items is an array in the order of selection and is replaced on every change.
]]

local State = require(script.Parent.Parent.Core.State)

local Selection = {}
Selection.__index = Selection

--- Creates an empty selection. Instances which leave the game are removed from it.
function Selection.new(scope)
	local self = setmetatable({
		Items = State.value({}),
		--- A request for an instance: { Class, OnPicked }. Explorer answers it instead of selecting.
		Pick = State.value(nil),
		_map = {},
		_pivot = nil,
	}, Selection)

	local watchers = scope:Child()
	scope:Add(self.Items:onChange(function(items)
		watchers:Clear()
		for _, instance in items do
			if typeof(instance) ~= "Instance" then
				continue -- A RemoteInstance, which this client can't watch
			end
			watchers:Connect(instance.AncestryChanged, function()
				if not instance:IsDescendantOf(game) then
					self:Remove(instance)
				end
			end)
		end
	end))
	return self
end

--- Replaces the selection. The pivot, which ranges start from, becomes the first instance unless one is given.
function Selection:Set(instances: { Instance }, pivot: Instance?)
	local map, items = {}, {}
	for _, instance in instances do
		if not map[instance] then
			map[instance] = true
			table.insert(items, instance)
		end
	end
	self.Pick:set(nil) -- What it would have been written to isn't selected any more
	self._map = map
	self._pivot = pivot or items[1]
	self.Items:set(items)
end

--- Returns whether an instance is selected.
function Selection:Has(instance: Instance): boolean
	return self._map[instance] == true
end

--- Adds or removes an instance and makes it the pivot.
function Selection:Toggle(instance: Instance)
	local items = table.clone(self.Items:get())
	local index = table.find(items, instance)
	if index then
		table.remove(items, index)
	else
		table.insert(items, instance)
	end
	self:Set(items, instance)
end

--- Removes an instance if it is selected.
function Selection:Remove(instance: Instance)
	local items = table.clone(self.Items:get())
	local index = table.find(items, instance)
	if index then
		table.remove(items, index)
		self:Set(items, if self._pivot == instance then nil else self._pivot)
	end
end

--- Selects everything between the pivot and an instance, given the order in which they are shown.
function Selection:SetRange(order: { Instance }, instance: Instance)
	local from, to = table.find(order, self._pivot :: any), table.find(order, instance)
	if not from or not to then
		self:Set({ instance })
		return
	end
	self:Set(table.move(order, math.min(from, to), math.max(from, to), 1, {}), self._pivot)
end

return Selection
