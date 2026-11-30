return function(Vargs)
	local Server = Vargs.Server
	local Service = Vargs.Service

	local Variables = Server.Variables
	local Commands = Server.Commands

	local Settings = Server.Settings
	local Anti = Server.Anti
	local Functions = Server.Functions
	local Logs = Server.Logs
	local Remote = Server.Remote
	local Admin = Server.Admin
	local Core = Server.Core

	local ServerContext = require(script.ServerContext)
	local ServerNewDex = {}

	local newDex_main = script:WaitForChild("Dex_Client", 120)
	local Event = ServerNewDex.Event

	if not newDex_main then
		warn("New Dex unable to be located?")
	else
		newDex_main = newDex_main:Clone()
		for _, BaseScript in ipairs(newDex_main:GetDescendants()) do
			if BaseScript.ClassName == "LocalScript" then
				BaseScript.Disabled = false
			end
		end
	end

	-- The client builds its own API data with ReflectionService

	ServerNewDex.newDex_main = newDex_main
	ServerNewDex.Event = nil
	ServerNewDex.LogEvent = nil -- RemoteEvent for pushing logs to clients
	ServerNewDex.Authorized = {} --// Users who have been given Dex and are authorized to use the remote event

	-- Server-side log capturing
	local LogService = Service.LogService
	local ServerLogHistory = {} -- Shared log history
	local MAX_LOG_HISTORY = 500

	-- Capture server logs and broadcast to all authorized Dex clients
	LogService.MessageOut:Connect(function(message, messageType)
		local logEntry = {
			message = message,
			messageType = messageType,
			timestamp = os.time(),
		}
		table.insert(ServerLogHistory, logEntry)

		-- Keep log history under limit
		if #ServerLogHistory > MAX_LOG_HISTORY then
			table.remove(ServerLogHistory, 1)
		end

		-- Broadcast to all authorized Dex clients (not just those viewing server console)
		if ServerNewDex.LogEvent then
			for player, data in pairs(ServerNewDex.Authorized) do
				if player and player.Parent and not data.Revoked then
					ServerNewDex.LogEvent:FireClient(player, logEntry)
				end
			end
		end
	end)

	-- Waits until instances created so far are sent to clients. They would receive nil for an instance returned sooner.
	local function waitForReplication()
		task.wait()
		task.wait()
	end

	-- Scripts saved with Dex's script editor are kept in the player's Adonis data under this key
	local SAVED_SCRIPTS_KEY = "DexScripts"
	local MAX_SCRIPTS = 100
	local MAX_SCRIPT_NAME = 60
	local MAX_SCRIPT_SOURCE = 100000
	local MAX_SAVED_SOURCE = 1000000 -- All of a player's scripts together, to stay within the size of their data
	-- The scripts as JSON, which is how they're stored. Escapes can make that much longer than the scripts, and the
	-- player's other data, such as warnings and notes, must still fit in the same 4 MB entry.
	local MAX_SAVED_JSON = 1500000
	local SYNTAX_CHECK_INTERVAL = 0.2 -- Seconds between a player's syntax checks

	-- Returns the scripts a player saved, as an array of { Name, Source } within their data
	local function savedScripts(player: Player)
		local data = Core.GetPlayer(player)
		local list = data[SAVED_SCRIPTS_KEY]
		if type(list) ~= "table" then
			list = {}
			data[SAVED_SCRIPTS_KEY] = list
		end
		return list
	end

	-- Returns a script's name if it can be used, or errors with the reason
	local function checkScriptName(name)
		assert(type(name) == "string", "The name must be text.")
		name = string.match(name, "^%s*(.-)%s*$")
		assert(name ~= "", "The name can't be empty.")
		assert(#name <= MAX_SCRIPT_NAME, `The name can't be longer than {MAX_SCRIPT_NAME} characters.`)
		assert(not string.find(name, "%c"), "The name can't contain control characters.")
		assert(utf8.len(name), "The name contains characters that can't be saved.")
		return name
	end

	local function findScript(list, name: string): number?
		for index, entry in list do
			if entry.Name == name then
				return index
			end
		end
		return nil
	end

	local Actions = {
		destroy = function(p: Player, args, realPlr: Player)
			if args[1]:IsA("Player") then
				if Admin.GetLevel(args[1]) < Admin.GetLevel(realPlr) then
					args[1]:Destroy()
				else
					Remote.MakeGui(realPlr, "Output", {
						Title = "Missing Permissions",
						Message = `You do not have the permission to delete player {args[1].DisplayName} (@{args[1].Name})`,
					})
				end
			else
				args[1]:Destroy()
			end
			return true
		end,
		clearclipboard = function(Player: Player, args)
			Player.Clipboard = {}
			return true
		end,
		duplicate = function(Player: Player, args)
			local obj = args[1]
			local par = args[2]

			local new = obj:Clone()
			new.Parent = par
			waitForReplication()

			return new
		end,
		copy = function(Player: Player, args)
			local obj = args[1]
			local new = assert(obj:Clone(), "This instance can't be copied.")
			table.insert(Player.Clipboard, new)

			return true -- The copy has no parent, so the client wouldn't receive it
		end,
		paste = function(Player: Player, args)
			local parent = args[1]
			local pastedObjects = {}

			for _, v in pairs(Player.Clipboard) do
				local cloned = v:Clone()
				cloned.Parent = parent
				table.insert(pastedObjects, cloned)
			end

			waitForReplication()

			return pastedObjects
		end,
		setproperty = function(Player: Player, args)
			local obj = args[1]
			local prop = args[2]
			local value = args[3]

			-- Auto-add rbxassetid:// prefix for asset ID properties if user just entered a number
			if type(value) == "string" then
				local propLower = prop:lower()
				-- Check if this is an asset ID property
				local isAssetIdProp = propLower:match("id$")
					or propLower:match("texture")
					or propLower:match("image")
					or propLower:match("sound")
					or propLower:match("mesh")
					or propLower:match("skybox")
					or propLower:match("decal")

				-- If it's an asset property and the value is just digits, add the prefix
				if isAssetIdProp and value:match("^%d+$") then
					value = "rbxassetid://" .. value
				end
			end

			-- Instances that only exist on the client arrive as nil, so nil never clears anything (see clear)
			-- Removing players is up to destroy, which compares ranks
			if value == nil or (prop == "Parent" and obj:IsA("Player")) then
				return false
			end

			obj[prop] = value
			return true
		end,
		setpropertyattribute = function(Player: Player, args)
			local obj = args[1]
			local attributeName = args[2]
			local value = args[3]

			if value == nil then
				return false
			end

			obj:SetAttribute(attributeName, value)
			return true
		end,
		-- Views the game as the server sees it
		servercontext = function(_Player: Player, args, realPlr: Player)
			return ServerContext.request(realPlr, table.unpack(args, 1, table.maxn(args)))
		end,
		-- Sets a property to nil or removes an attribute. Parent is excluded, because that is what destroy is for.
		clear = function(Player: Player, args)
			local obj, name, isAttribute = args[1], args[2], args[3]
			if isAttribute then
				obj:SetAttribute(name, nil)
			else
				assert(name ~= "Parent", "Parent can't be cleared.")
				obj[name] = nil
			end
			return true
		end,
		-- Replaces a model by all of its children, including those which aren't streamed to the client.
		ungroup = function(Player: Player, args)
			local model = args[1]
			assert(model:IsA("Model") and not model:IsA("WorldRoot"), "Only models can be ungrouped.")
			local parent = assert(model.Parent, "The model has no parent.")
			local children = model:GetChildren()
			for _, child in children do
				child.Parent = parent
			end
			model:Destroy()
			waitForReplication()

			return children
		end,
		instancenew = function(Player: Player, args)
			local new = Service.New(args[1], args[2])
			waitForReplication()

			return new
		end,
		callfunction = function(Player: Player, args)
			local rets = { pcall(function()
				return (args[1][args[2]](args[1]))
			end) }
			table.remove(rets, 1)
			return rets
		end,
		callremote = function(Player: Player, args)
			if args[1]:IsA("RemoteFunction") then
				return args[1]:InvokeClient(table.unpack(args[2]))
			elseif args[1]:IsA("RemoteEvent") then
				args[1]:FireClient(table.unpack(args[2]))
			elseif args[1]:IsA("BindableFunction") then
				return args[1]:Invoke(table.unpack(args[2]))
			elseif args[1]:IsA("BindableEvent") then
				args[1]:Fire(table.unpack(args[2]))
			end
		end,
		addtag = function(Player: Player, args)
			local obj = args[1]
			local tag = args[2]

			if typeof(obj) ~= "Instance" then
				return "Invalid target."
			end

			if type(tag) ~= "string" or tag == "" then
				return "Invalid tag."
			end

			local CollectionService = game:GetService("CollectionService")
			CollectionService:AddTag(obj, tag)

			return true
		end,

		removetag = function(Player: Player, args)
			local obj = args[1]
			local tag = args[2]

			if typeof(obj) ~= "Instance" then
				return "Invalid target."
			end

			local CollectionService = game:GetService("CollectionService")
			CollectionService:RemoveTag(obj, tag)

			return true
		end,

		loadstring = function(Player: Player, args, realPlr: Player)
			assert(Settings.CodeExecution, "CodeExecution must be enabled for this to work.")
			-- Compile to bytecode and validate
			local bytecode = Core.Bytecode(assert(args[1], "Missing Script code (argument #1)"))
			assert(
				string.find(bytecode, "\27Lua"),
				`Script unable to be created: {string.gsub(bytecode, "Loadstring%.LuaX:%d+:", "")}`
			)

			-- Create and run the script
			local cl = Core.NewScript("Script", args[1], true)
			cl.Name = "[Adonis] Script"
			cl.Disabled = false
			cl.Parent = Service.ServerScriptService

			return true
		end,

		loadstringclient = function(Player: Player, args, realPlr: Player)
			assert(Settings.CodeExecution, "CodeExecution must be enabled for this to work.")
			-- Use Adonis's Remote.LoadCode to execute on client
			-- This handles bytecode compilation and client execution automatically
			Remote.LoadCode(realPlr, args[1], false)
			return true
		end,

		-- The scripts the player saved with the script editor
		listscripts = function(_Player, _args, realPlr: Player)
			local result = {}
			for _, entry in savedScripts(realPlr) do
				table.insert(result, { Name = entry.Name, Source = entry.Source })
			end
			return result
		end,

		-- Saves a script, replacing one with the same name
		savescript = function(_Player, args, realPlr: Player)
			local name, source = checkScriptName(args[1]), args[2]
			assert(type(source) == "string", "The script must be text.")
			assert(#source <= MAX_SCRIPT_SOURCE, `Scripts can't be longer than {MAX_SCRIPT_SOURCE} characters.`)
			-- Data stores refuse text that isn't valid UTF-8, which would stop all of the player's data from saving
			assert(utf8.len(source), "The script contains characters that can't be saved.")

			local list = savedScripts(realPlr)
			local index = findScript(list, name)
			local total = #source
			for position, entry in list do
				if position ~= index then
					total += #entry.Source
				end
			end
			assert(total <= MAX_SAVED_SOURCE, "There isn't room for this script. Delete scripts you don't need.")
			assert(index or #list < MAX_SCRIPTS, `You can't save more than {MAX_SCRIPTS} scripts.`)
			local updated = table.clone(list)
			updated[index or #updated + 1] = { Name = name, Source = source }
			local encoded = game:GetService("HttpService"):JSONEncode(updated)
			assert(#encoded <= MAX_SAVED_JSON, "There isn't room for this script. Delete scripts you don't need.")
			if index then
				list[index] = { Name = name, Source = source }
			else
				table.insert(list, { Name = name, Source = source })
			end
			return true
		end,

		renamescript = function(_Player, args, realPlr: Player)
			local name, newName = checkScriptName(args[1]), checkScriptName(args[2])
			local list = savedScripts(realPlr)
			local index = assert(findScript(list, name), "That script doesn't exist.")
			assert(name == newName or not findScript(list, newName), "A script with that name already exists.")
			list[index] = { Name = newName, Source = list[index].Source }
			return true
		end,

		deletescript = function(_Player, args, realPlr: Player)
			local list = savedScripts(realPlr)
			local index = findScript(list, checkScriptName(args[1]))
			if index then
				table.remove(list, index)
			end
			return true
		end,

		-- Compiles code with the compiler that runs it, without running it. Returns the syntax error, if there is one.
		checksyntax = function(Player, args)
			local source = args[1]
			assert(type(source) == "string" and #source <= MAX_SCRIPT_SOURCE * 2, "Invalid code.")
			local now = os.clock()
			if Player.LastSyntaxCheck and now - Player.LastSyntaxCheck < SYNTAX_CHECK_INTERVAL then
				return { Throttled = true }
			end
			Player.LastSyntaxCheck = now

			local compiled, problem = Core.Loadstring(source, "LuaC")
			if compiled or type(problem) ~= "string" then
				return nil
			end
			-- The error is raised within the compiler, so it starts with the compiler's own position, which is removed.
			-- What remains is like [string "::Adonis::Loadstring::"]:5: '=' expected near 'x'
			local cleaned = string.gsub(problem, "^.-LuaX:%d+: ", "", 1)
			local line, message = string.match(cleaned, "%]:(%d+): ([^\n]+)")
			if not line then
				line, message = string.match(cleaned, ":(%d+): ([^\n]+)")
			end
			return { Line = tonumber(line) or 1, Message = message or string.match(cleaned, "^[^\n]*") }
		end,

		getserverloghistory = function(_Player: Player, _args, realPlr: Player)
			-- Send complete server log history to client
			return ServerLogHistory
		end,
	}

	function ServerNewDex.MakeEvent()
		if not Event then
			Event = Service.New("RemoteFunction", {
				Name = "NewDex_Event",
				Parent = game:GetService("ReplicatedStorage"),
			}, true, true)

			Event.OnServerInvoke = function(Plr: Player, Action, ...)
				local pData = ServerNewDex.Authorized[Plr]

				if not pData then
					return Anti.Detected(Plr, "kick", "Unauthorized to use the dex event")
				end

				-- Whoever was demoted since being given Dex may not use it any more
				-- They stay known, because being unknown here gets players kicked while their Dex may still be open
				if pData.Revoked or Admin.GetLevel(Plr) < pData.Level then
					pData.Revoked = true
					ServerContext.remove(Plr)
					error("You do not have permission to use Dex any more.")
				end

				local args = { ... }

				local Action = string.lower(assert(Action, "Method argument missing!"))
				local MethodFunction =
					assert(Actions[Action], `{Plr.Name} attempted to use an action that wasn't defined: {Action}`)

				if Action == "servercontext" then
					return MethodFunction(pData, args, Plr)
				end

				-- Whoever refers to instances by id can't receive them, so they're told about them by id as well
				local usesReferences = ServerContext.decode(Plr, args)
				local result = MethodFunction(pData, args, Plr)
				return if usesReferences then ServerContext.encode(Plr, result) else result
			end
		end

		-- Create LogEvent RemoteEvent for pushing server logs to clients
		if not ServerNewDex.LogEvent then
			ServerNewDex.LogEvent = Service.New("RemoteEvent", {
				Name = "NewDex_LogEvent",
				Parent = game:GetService("ReplicatedStorage"),
			}, true, true)
		end
	end

	function ServerNewDex.MakeLocalDexForPlayer(ply, dexGui, destination)
		if ply then
			if dexGui and destination then
				dexGui.Parent = destination
			end
		end
	end

	-- Lets a player use Dex's remotes for as long as they aren't demoted, and starts over if they already could
	function ServerNewDex.Authorize(ply)
		ServerContext.remove(ply)
		ServerNewDex.Authorized[ply] = {
			Clipboard = {},
			Level = Admin.GetLevel(ply),
		} --// double as per-player explorer-related data
	end

	-- Function used to give Dex to a player.
	function ServerNewDex.GiveDexToPlayer(ply)
		if ply then
			ServerNewDex.Authorize(ply)

			if not ServerNewDex.Event then
				ServerNewDex.MakeEvent()
			end
			ServerNewDex.MakeLocalDexForPlayer(ply, ServerNewDex.newDex_main:Clone(), ply:FindFirstChild("PlayerGui"))
		end
	end

	Commands.DexExplorerNew = {
		Prefix = Settings.Prefix,
		Commands = { "dexnew", "dexnewexplorer", "newdex", "dex", "dexexplorer" },
		Args = {}, --// kept for backwards compatibility
		Description = "Lets you explore the game using new Dex [Credits to LorekeeperZinnia]",
		AdminLevel = 300,
		Function = function(plr, args)
			ServerNewDex.Authorize(plr)

			if not ServerNewDex.Event then
				ServerNewDex.MakeEvent()
			end
			Remote.MakeLocal(plr, newDex_main:Clone(), "PlayerGui")
		end,
	}
	Logs:AddLog("Script", "NewDex Module Loaded")
end
