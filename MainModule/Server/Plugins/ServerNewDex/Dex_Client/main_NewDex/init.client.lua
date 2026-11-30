--[[
	New Dex
	Originally developed by Moon, who encouraged it to be edited and forked as long as the credits are kept.

	Dex is a debugging suite designed to help the user debug games and find any potential vulnerabilities.

	This script only puts Dex together. See the folders beside it:
		Core        state, cleanup, input and lists, independent of Dex
		Theme       colors, fonts and sizes
		Components  reusable controls
		Data        what is known about classes
		Stores      what Dex knows and shows, without any UI
		Actions     what can be done to instances
		Shell       windows, launcher and loading screen
		Apps        one folder per app; no app knows another
		Legacy      apps which still use the old library
]]

local Players = game:GetService("Players")

local VERSION = "Beta 1.1.0 Adonis"

local ClientAccess = require(script.Stores.ClientAccess)
local ClickToSelect = require(script.Apps.Explorer.ClickToSelect)
local Contexts = require(script.Stores.Contexts)
local ContextSwitcher = require(script.Shell.ContextSwitcher)
local ExplorerApp = require(script.Apps.Explorer)
local Instances = require(script.Actions.Instances)
local InstanceTree = require(script.Stores.InstanceTree)
local Launcher = require(script.Shell.Launcher)
local Legacy = require(script.Legacy)
local LoadingScreen = require(script.Shell.LoadingScreen)
local Menu = require(script.Components.Menu)
local New = require(script.Core.New)
local Properties = require(script.Stores.Properties)
local PropertiesApp = require(script.Apps.Properties)
local Reflection = require(script.Data.Reflection)
local RemoteInstance = require(script.Stores.RemoteInstance)
local Scope = require(script.Core.Scope)
local Selection = require(script.Stores.Selection)
local SelectionVisuals = require(script.Apps.Explorer.SelectionVisuals)
local ServerAccess = require(script.Stores.ServerAccess)
local ServerTree = require(script.Stores.ServerTree)
local Settings = require(script.Stores.Settings)
local State = require(script.Core.State)
local Workspace = require(script.Shell.Workspace)

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local dex = script
local scope = Scope.new()

local loadingScope = scope:Child()
local setProgress = LoadingScreen(loadingScope, playerGui, VERSION)

setProgress("Reading classes", 0.2)
local api = Reflection.FetchAPI()
local rmd = Reflection.FetchRMD(api)

setProgress("Preparing", 0.5)
local shellGui = New(scope, "ScreenGui", { Name = "Dex_Shell", DisplayOrder = 8, Parent = playerGui })
local launcherGui =
	New(scope, "ScreenGui", { Name = "Dex_Launcher", DisplayOrder = 12, IgnoreGuiInset = true, Parent = playerGui })
local overlay = New(scope, "ScreenGui", { Name = "Dex_Overlay", DisplayOrder = 100000, Parent = playerGui })

local function createContext(tree, access, isServer)
	local selection = Selection.new(scope)
	return {
		Tree = tree,
		Selection = selection,
		Properties = Properties.new(scope, selection, Settings, api, rmd, access),
		Actions = Instances.new(selection, tree, Settings, api, isServer),
	}
end

RemoteInstance.setClasses(api.Classes)
local serverAccess = ServerAccess.new(api)
local client = createContext(InstanceTree.new(scope, Settings, rmd), ClientAccess, false)
local server = createContext(ServerTree.new(scope, Settings, rmd), serverAccess, true)

setProgress("Loading apps", 0.7)
local legacy = Legacy.new({
	Gui = playerGui,
	Settings = Settings,
	API = api,
	RMD = rmd,
	Actions = client.Actions,
	Tree = client.Tree,
	Version = VERSION,
})

local windows = Workspace.new(scope, shellGui)
local explorer, propertiesWindow
local contexts = Contexts.new(scope, {
	Client = client,
	Server = server,
	Access = serverAccess,
	IsShown = function()
		return explorer.Open:get() or propertiesWindow.Open:get()
	end,
})
explorer = windows:AddWindow({
	Title = "Explorer",
	Dock = "Right",
	Build = function(windowScope, content)
		ContextSwitcher(windowScope, content, {
			Context = contexts.Current,
			OnSelected = function(name)
				Menu.close()
				contexts:Switch(name)
			end,
			Build = function(appScope, body, name)
				local context = (contexts :: any)[name]
				ExplorerApp(appScope, body, {
					Tree = context.Tree,
					Selection = context.Selection,
					Actions = context.Actions,
					IsServer = name == "Server",
					API = api,
					Overlay = overlay,
					ViewModel = function(instance)
						task.spawn(legacy.ViewModel, legacy, instance)
					end,
				})
			end,
		})
	end,
})
propertiesWindow = windows:AddWindow({
	Title = "Properties",
	Dock = "Right",
	Build = function(windowScope, content)
		ContextSwitcher(windowScope, content, {
			Context = contexts.Current,
			Build = function(appScope, body, name)
				local context = (contexts :: any)[name]
				PropertiesApp(appScope, body, {
					Properties = context.Properties,
					Selection = context.Selection,
					Settings = Settings,
					Overlay = overlay,
					OpenEditor = function(...)
						task.spawn(legacy.OpenEditor, legacy, ...)
					end,
				})
			end,
		})
	end,
})
for _, context in { client, server } do
	scope:Add(propertiesWindow.Open:onChange(function()
		context.Selection.Pick:set(nil)
	end))
end
-- Outlines whatever is selected in the context that is shown
local shownSelection = { Items = State.value({}) }
local function showSelection()
	shownSelection.Items:set(contexts:Get().Selection.Items:get())
end
scope:Add(contexts.Current:onChange(showSelection))
scope:Add(client.Selection.Items:onChange(showSelection))
scope:Add(server.Selection.Items:onChange(showSelection))
SelectionVisuals(scope, playerGui, shownSelection, Settings)
ClickToSelect(scope, contexts, Settings)

local function toApp(name, window)
	return {
		Name = name,
		Open = window.Open,
		SetOpen = function(open)
			window.Open:set(open)
		end,
	}
end

local OWN_GUIS = { Dex_Loading = true, Dex_Shell = true, Dex_Launcher = true, Dex_Overlay = true, Dex_SelectionVisuals = true }

-- Removes everything of this Dex, but not the one that replaces it, if given
local function unload(replacement: Instance?)
	if scope:IsDestroyed() then
		return
	end
	Menu.close()
	legacy:Stop()
	scope:Destroy()
	for _, gui in playerGui:GetChildren() do
		-- The scope removed this Dex's own, so any that are left belong to the replacement
		if string.find(gui.Name, "^Dex_") and gui ~= replacement and not OWN_GUIS[gui.Name] then
			gui:Destroy()
		end
	end
	dex:Destroy()
end

-- Two at once would receive each other's updates from the server
scope:Connect(playerGui.ChildAdded, function(child)
	if child.Name == "Dex_Client" and child ~= dex.Parent then
		unload(child)
	end
end)

Launcher(scope, launcherGui, {
	Apps = {
		toApp("Explorer", explorer),
		toApp("Properties", propertiesWindow),
		legacy:GetApp("Console", "Console"),
		legacy:GetApp("ModelViewer", "Model Viewer"),
		legacy:GetApp("SettingsEditor", "Settings"),
		legacy:GetApp("AboutMenu", "About"),
	},
	OnUnload = function()
		unload()
	end,
})

setProgress("Ready", 1)
explorer.Open:set(true)
propertiesWindow.Open:set(true)
loadingScope:Destroy()
