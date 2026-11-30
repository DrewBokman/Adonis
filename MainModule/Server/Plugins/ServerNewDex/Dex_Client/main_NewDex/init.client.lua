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
		Apps        one folder or module per app; no app knows another
]]

local Players = game:GetService("Players")

local VERSION = "Beta 1.1.0 Adonis"

local ClientAccess = require(script.Stores.ClientAccess)
local AboutApp = require(script.Apps.About)
local ClickToSelect = require(script.Apps.Explorer.ClickToSelect)
local CodeAssist = require(script.Stores.CodeAssist)
local ConsoleApp = require(script.Apps.Console)
local Contexts = require(script.Stores.Contexts)
local ContextSwitcher = require(script.Shell.ContextSwitcher)
local Editors = require(script.Components.Editors)
local Executor = require(script.Stores.Executor)
local ExplorerApp = require(script.Apps.Explorer)
local Instances = require(script.Actions.Instances)
local InstanceTree = require(script.Stores.InstanceTree)
local Launcher = require(script.Shell.Launcher)
local LoadingScreen = require(script.Shell.LoadingScreen)
local Logs = require(script.Stores.Logs)
local Menu = require(script.Components.Menu)
local ModelViewerApp = require(script.Apps.ModelViewer)
local New = require(script.Core.New)
local Properties = require(script.Stores.Properties)
local PropertiesApp = require(script.Apps.Properties)
local Reflection = require(script.Data.Reflection)
local RemoteInstance = require(script.Stores.RemoteInstance)
local Scope = require(script.Core.Scope)
local ScriptEditorApp = require(script.Apps.ScriptEditor)
local Scripts = require(script.Stores.Scripts)
local Selection = require(script.Stores.Selection)
local SelectionVisuals = require(script.Apps.Explorer.SelectionVisuals)
local ServerAccess = require(script.Stores.ServerAccess)
local ServerTree = require(script.Stores.ServerTree)
local Settings = require(script.Stores.Settings)
local SettingsApp = require(script.Apps.Settings)
local State = require(script.Core.State)
local Workspace = require(script.Shell.Workspace)

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local dex = script
local scope = Scope.new()

local loadingScope = scope:Child()
local setProgress, closeLoading = LoadingScreen(loadingScope, playerGui, VERSION)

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
local logs = Logs.new(scope)
local viewed = State.value(nil)
local settingsOpened = State.value(0)
local windows = Workspace.new(scope, shellGui)
local showSelection
local explorer, propertiesWindow, modelWindow, settingsWindow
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
						viewed:set(instance)
						modelWindow.Open:set(true)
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
					OpenEditor = function(typeName, value, onApply)
						Editors(appScope, overlay, typeName, value, onApply)
					end,
				})
			end,
		})
	end,
})
-- The console and the script editor run code through the same executor, on the same side, with the same help
local executor = Executor.new()
local codeAssist = CodeAssist.new(api)
local savedScripts = Scripts.new()
local runView = State.value("Client")
local editorIncoming = State.value(nil)
local consoleOpen, editorOpen = State.value(false), State.value(false)
local consoleWindow, editorWindow
consoleWindow = windows:AddWindow({
	Title = "Console",
	Size = Vector2.new(720, 420),
	Build = function(windowScope, content)
		ConsoleApp(windowScope, content, {
			Logs = logs,
			Executor = executor,
			Overlay = overlay,
			Open = consoleOpen,
			View = runView,
			CodeAssist = codeAssist,
			Scripts = savedScripts,
			OpenEditor = function(code)
				editorWindow.Open:set(true)
				if code then
					editorIncoming:set({ Code = code })
				end
			end,
		})
	end,
})
scope:Add(consoleWindow.Open:onChange(function(open)
	consoleOpen:set(open)
end))
editorWindow = windows:AddWindow({
	Title = "Script Editor",
	Size = Vector2.new(820, 520),
	Build = function(windowScope, content)
		ScriptEditorApp(windowScope, content, {
			Scripts = savedScripts,
			Executor = executor,
			CodeAssist = codeAssist,
			Overlay = overlay,
			View = runView,
			Open = editorOpen,
			Incoming = editorIncoming,
			ShowConsole = function()
				consoleWindow.Open:set(true)
			end,
		})
	end,
})
scope:Add(editorWindow.Open:onChange(function(open)
	editorOpen:set(open)
end))
modelWindow = windows:AddWindow({
	Title = "Model Viewer",
	Size = Vector2.new(380, 300),
	Build = function(windowScope, content)
		ModelViewerApp(windowScope, content, {
			Viewed = viewed,
			Overlay = overlay,
			GetPath = function(instance)
				return client.Actions:GetPath(instance)
			end,
			Close = function()
				modelWindow.Open:set(false)
			end,
		})
	end,
})
scope:Add(modelWindow.Open:onChange(function(open)
	if not open then
		viewed:set(nil)
	end
end))
settingsWindow = windows:AddWindow({
	Title = "Settings",
	Size = Vector2.new(360, 480),
	Build = function(windowScope, content)
		SettingsApp(windowScope, content, {
			Settings = Settings,
			Opened = settingsOpened,
			OnChanged = function(category)
				for _, context in { client, server } do
					if category == "Explorer" then
						context.Tree:Refresh()
					else
						context.Properties.Refresh()
					end
				end
				showSelection()
			end,
		})
	end,
})
scope:Add(settingsWindow.Open:onChange(function()
	settingsOpened:set(settingsOpened:get() + 1)
end))
local aboutWindow = windows:AddWindow({
	Title = "About",
	Size = Vector2.new(340, 360),
	Build = function(windowScope, content)
		AboutApp(windowScope, content, { Version = VERSION })
	end,
})
for _, context in { client, server } do
	scope:Add(propertiesWindow.Open:onChange(function()
		context.Selection.Pick:set(nil)
	end))
end
-- Outlines whatever is selected in the context that is shown
local shownSelection = { Items = State.value({}) }
showSelection = function()
	-- A copy, so that they're outlined again if only the settings changed
	shownSelection.Items:set(table.clone(contexts:Get().Selection.Items:get()))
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

local function unload()
	if not scope:IsDestroyed() then
		Menu.close()
		scope:Destroy()
		dex:Destroy()
	end
end

-- Two at once would receive each other's updates from the server
scope:Connect(playerGui.ChildAdded, function(child)
	if child.Name == "Dex_Client" and child ~= dex.Parent then
		unload()
	end
end)

Launcher(scope, launcherGui, {
	Apps = {
		toApp("Explorer", explorer),
		toApp("Properties", propertiesWindow),
		toApp("Console", consoleWindow),
		toApp("Script Editor", editorWindow),
		toApp("Model Viewer", modelWindow),
		toApp("Settings", settingsWindow),
		toApp("About", aboutWindow),
	},
	OnUnload = unload,
})

setProgress("Ready", 1)
explorer.Open:set(true)
propertiesWindow.Open:set(true)
closeLoading()
