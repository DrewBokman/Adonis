--[[
	Runs the apps and editors that haven't been moved to the new UI yet, on the library they were written for.
	Nothing else may use that library, so that it can be removed along with this module.
]]

local Players = game:GetService("Players")

local State = require(script.Parent.Core.State)

local PIXEL = 16

local Legacy = {}
Legacy.__index = Legacy

local function create(data)
	local instances = {}
	for _, entry in data do
		instances[entry[1]] = Instance.new(entry[2])
	end
	for _, entry in data do
		for property, value in entry[3] do
			if typeof(value) == "table" then
				instances[entry[1]][property] = instances[value[1]]
			else
				instances[entry[1]][property] = value
			end
		end
	end
	return instances[1]
end

local function createSimple(className, properties)
	local instance = Instance.new(className)
	for property, value in properties do
		(instance :: any)[property] = value
	end
	return instance
end

-- Stand-ins for what the legacy apps used of the old Explorer and Properties
local function createAdapters(context, misc)
	return {
		Explorer = {
			MiscIcons = misc,
			GetInstancePath = function(instance)
				return context.Actions:GetPath(instance)
			end,
			SetSortingEnabled = function(enabled)
				context.Settings.Explorer.Sorting = enabled
				context.Tree:Refresh()
			end,
			InitClickToSelect = function() end, -- Reads the setting itself
		},
		Properties = {
			TypeNameConvert = { number = "double", boolean = "bool" },
			ToNumberTypes = { int = true, int64 = true, float = true, double = true },
		},
	}
end

--- Loads the legacy apps. Context: Gui, Settings, API, RMD, Actions, Tree and Version.
function Legacy.new(context)
	local player = Players.LocalPlayer
	local services = setmetatable({}, {
		__index = function(_, name)
			return game:GetService(name)
		end,
	})
	local main = {
		AppControls = {},
		DisplayOrders = { SideWindow = 8, Window = 10, Menu = 100000, Core = 101000 },
		Elevated = false,
		GuiHolder = context.Gui,
		Mouse = player:GetMouse(),
		Version = context.Version,
	}
	local self = setmetatable({ _editors = {}, _apps = {}, _main = main }, Legacy)

	local function dependencies()
		return {
			Main = main,
			Lib = self._lib,
			Apps = self._apps,
			Settings = context.Settings,
			API = context.API,
			RMD = context.RMD,
			env = {},
			service = services,
			plr = player,
			create = create,
			createSimple = createSimple,
		}
	end

	local library = require(script.Lib) :: any
	library.InitDeps(dependencies())
	self._lib = library.Main()
	library.InitDeps(dependencies())

	local misc = self._lib.IconMap.new("rbxassetid://6511490623", 256, 256, PIXEL, PIXEL)
	misc:SetDict({ Expand_Over = 24, Expand = 25, Collapse_Over = 26, Collapse = 27, Delete = 7 })
	main.MiscIcons = misc
	for name, adapter in createAdapters(context, misc) do
		self._apps[name] = adapter
	end

	local controls = {}
	for _, name in { "Console", "ModelViewer", "SettingsEditor", "AboutMenu" } do
		local control = require(script[name]) :: any
		control.InitDeps(dependencies())
		self._apps[name] = control.Main()
		controls[name] = control
	end
	library.InitAfterMain(self._apps)
	for _, control in controls do
		control.InitAfterMain(self._apps)
	end
	for name in controls do
		self._apps[name].Init()
		self._apps[name].Window.Alignable = false -- Docking belongs to the new workspace
	end
	self._lib.Window.Init()
	return self
end

--- Returns a legacy app as a launcher entry.
function Legacy:GetApp(id: string, name: string)
	local window = self._apps[id].Window
	local open = State.value(false)
	window.OnActivate:Connect(function()
		open:set(true)
	end)
	window.OnDeactivate:Connect(function()
		open:set(false)
	end)
	return {
		Name = name,
		Open = open,
		SetOpen = function(isOpen)
			task.spawn(function()
				if isOpen then
					window:Show()
				else
					window:Hide()
				end
			end)
		end,
	}
end

--- Stops what legacy apps run continuously, before their windows are destroyed.
function Legacy:Stop()
	pcall(self._apps.ModelViewer.StopViewModel)
end

--- Opens the model viewer.
function Legacy:ViewModel(instance: Instance)
	self._apps.ModelViewer.ViewModel(instance)
end

--- Opens the editor of a color or sequence. onChanged is called with the new value once it is confirmed.
function Legacy:OpenEditor(typeName: string, value, position: Vector2, onChanged)
	local kind = if typeName == "Color3" then "ColorPicker"
		elseif typeName == "BrickColor" then "BrickColorPicker"
		else `{typeName}Editor`
	local editor = self._editors[kind]
	if not editor then
		editor = { Object = self._lib[kind].new(), OnChanged = nil }
		self._editors[kind] = editor
		editor.Object.OnSelect:Connect(function(result)
			if editor.OnChanged then
				editor.OnChanged(if kind == "BrickColorPicker" then BrickColor.new(result) else result)
			end
		end)
		if kind == "BrickColorPicker" then
			editor.Object.Gui.DisplayOrder = self._main.DisplayOrders.Menu
			editor.Object.ReverseYOffset = 26
			editor.Object:SetMoreColorsVisible(false)
		end
	end

	editor.OnChanged = onChanged
	if kind == "BrickColorPicker" then
		editor.Object:Show(position.X, position.Y, value)
		return
	end
	if value then
		if kind == "ColorPicker" then
			editor.Object:SetColor(value)
		else
			editor.Object:SetSequence(value)
		end
	end
	editor.Object:Show()
end

return Legacy
