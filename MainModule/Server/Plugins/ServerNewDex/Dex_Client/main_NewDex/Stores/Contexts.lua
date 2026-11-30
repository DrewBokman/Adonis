--[[
	The two views of the game: what this client sees, and what the server sees. Each has its own tree, selection,
	properties and actions, so switching doesn't lose anything.
]]

local State = require(script.Parent.Parent.Core.State)

local POLL_INTERVAL = 0.5

local Contexts = {}
Contexts.__index = Contexts

--[[
	Options: Client and Server, each { Tree, Selection, Properties, Actions }, the server's Access, and IsShown(),
	whether anything of them is visible.
]]
function Contexts.new(scope, options)
	local self = setmetatable({
		--- "Client" or "Server"
		Current = State.value("Client"),
		Client = options.Client,
		Server = options.Server,
		_started = false,
		_switch = 0,
	}, Contexts)

	scope:Add(self.Server.Tree.Restarted:Connect(function()
		self.Server.Selection:Set({})
	end))
	scope:Add(options.Access.Missing:Connect(function(instance)
		self.Server.Selection:Remove(instance)
	end))
	-- Checks the scope rather than being cancelled by it, since a thread waiting for the server can't be
	task.spawn(function()
		while not scope:IsDestroyed() do
			task.wait(POLL_INTERVAL)
			if scope:IsDestroyed() then
				break
			elseif self._started and self.Current:get() == "Server" and options.IsShown() then
				pcall(function()
					self.Server.Tree:Poll()
					options.Access:Poll()
				end)
			end
		end
	end)
	return self
end

--- Returns the context that is shown.
function Contexts:Get()
	return (self :: any)[self.Current:get()]
end

--- Selects an instance of this client in the context that is shown.
function Contexts:Select(instance: Instance)
	task.spawn(function()
		local context = self:Get()
		local item = if context == self.Server then self.Server.Tree:Locate(instance) else instance
		if item then
			context.Selection:Set({ item })
			context.Tree:Reveal(item)
		end
	end)
end

--- Shows a context, and selects in it whatever is selected in the other one and exists in both.
function Contexts:Switch(name: string)
	if self.Current:get() == name then
		return
	end
	self._switch += 1
	local switch = self._switch
	local selected = self:Get().Selection.Items:get()
	self:Get().Selection.Pick:set(nil)
	self.Current:set(name)

	if name == "Client" then
		local instances = {}
		for _, remote in selected do
			local instance = remote.Instance
			if instance and instance:IsDescendantOf(game) then
				table.insert(instances, instance)
			end
		end
		if #instances > 0 then
			self.Client.Selection:Set(instances)
			self.Client.Tree:Reveal(instances[1])
		end
		return
	end

	local before = self.Server.Selection.Items:get()
	task.spawn(function()
		self.Server.Tree:Start()
		self._started = true
		local previous = self.Server.Selection.Items:get()
		if previous ~= before and #previous > 0 then
			return -- Something was selected while this was loading
		end
		local remotes = {}
		for index = 1, math.min(#selected, 50) do
			local remote = self.Server.Tree:Locate(selected[index])
			if remote then
				table.insert(remotes, remote)
			end
		end
		if switch == self._switch and #remotes > 0 and self.Server.Selection.Items:get() == previous then
			self.Server.Selection:Set(remotes)
			self.Server.Tree:Reveal(remotes[1])
		end
	end)
end

return Contexts
