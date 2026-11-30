--[[
	Console: shows what is logged on this client or the server, and runs code there, with completion and linting.
	Saved scripts can be run from it, and its code opened in the script editor.
]]

local UserInputService = game:GetService("UserInputService")

local CodeField = require(script.Parent.Parent.Components.CodeField)
local Dialog = require(script.Parent.Parent.Components.Dialog)
local IconButton = require(script.Parent.Parent.Components.IconButton)
local Menu = require(script.Parent.Parent.Components.Menu)
local Label = require(script.Parent.Parent.Components.Label)
local New = require(script.Parent.Parent.Core.New)
local Row = require(script.Row)
local SegmentedControl = require(script.Parent.Parent.Components.SegmentedControl)
local State = require(script.Parent.Parent.Core.State)
local TextField = require(script.Parent.Parent.Components.TextField)
local Theme = require(script.Parent.Parent.Theme)
local VirtualList = require(script.Parent.Parent.Components.VirtualList)

local TOP = 38
local COMMAND = 40
local DETAIL = 96
local PROBLEM = 20 -- Height of the line describing a problem with the code
local CHECK_DELAY = 0.6 -- Seconds without typing before the server checks the code
local FILTERS = {
	{ Text = "Output", Types = { Enum.MessageType.MessageOutput } },
	{ Text = "Info", Types = { Enum.MessageType.MessageInfo } },
	{ Text = "Warn", Types = { Enum.MessageType.MessageWarning } },
	{ Text = "Error", Types = { Enum.MessageType.MessageError } },
}

--[[
	Fills a window. Context: Logs, Executor, Overlay, Open (a state of whether the window is open), View (a state of
	"Client" or "Server"), CodeAssist, Scripts (the saved scripts) and OpenEditor(code?), which opens the script
	editor, with the code given as a new script.
]]
return function(scope, content: Frame, context)
	local logs, executor, assist = context.Logs, context.Executor, context.CodeAssist
	local view = context.View or State.value("Client")
	local query, code = State.value(""), State.value("")
	local textSize = State.value(14)
	local selected = State.value(nil)
	local shown = State.value({})
	local filters = {}
	for _, filter in FILTERS do
		filters[filter.Types[1]] = State.value(true)
	end

	local function update()
		local needle, result = string.lower(query:get()), {}
		for _, entry in logs[view:get()]:get() do
			local isShown = not filters[entry.Type] or filters[entry.Type]:get()
			if isShown and (needle == "" or string.find(string.lower(entry.Text), needle, 1, true)) then
				table.insert(result, entry)
			end
		end
		shown:set(result)
	end
	for _, name in { "Client", "Server" } do
		scope:Add(logs[name]:onChange(function()
			if view:get() == name and context.Open:get() then
				update()
			end
		end))
	end
	scope:Add(context.Open:onChange(function(open)
		if open then
			update() -- Nothing was done while it was closed
		end
	end))
	scope:Add(query:onChange(update))
	scope:Add(view:onChange(function()
		selected:set(nil)
		update()
	end))
	for _, filter in filters do
		scope:Add(filter:onChange(update))
	end
	update()

	local bar = New(scope, "Frame", {
		Position = UDim2.fromOffset(8, 4),
		Size = UDim2.new(1, -16, 0, TOP - 10),
		Parent = content,
	})
	SegmentedControl(scope, {
		Choices = { "Client", "Server" },
		Value = view,
		OnSelected = function(name)
			view:set(name)
		end,
		Props = { Size = UDim2.new(0, 130, 1, 0), Parent = bar },
	})
	local x = 136
	for _, filter in FILTERS do
		local state = filters[filter.Types[1]]
		IconButton(scope, {
			Active = state,
			OnActivated = function()
				state:set(not state:get())
			end,
			Props = {
				Position = UDim2.fromOffset(x, 2),
				Size = UDim2.fromOffset(48, 24),
				Text = filter.Text,
				Parent = bar,
			},
		})
		x += 48
	end
	TextField(scope, {
		Clearable = true,
		Placeholder = "Filter",
		Text = query,
		Props = {
			Position = UDim2.fromOffset(x + 6, 2),
			Size = UDim2.new(1, -x - 6 - 226, 0, Theme.Control),
			Parent = bar,
		},
	})
	local function corner(text, offset, width, onActivated)
		return IconButton(scope, {
			OnActivated = onActivated,
			Props = {
				Position = UDim2.new(1, offset, 0, 2),
				Size = UDim2.fromOffset(width, 24),
				Text = text,
				Parent = bar,
			},
		})
	end
	corner("A-", -104, 26, function()
		textSize:set(math.max(10, textSize:get() - 1))
	end)
	corner("A+", -78, 26, function()
		textSize:set(math.min(28, textSize:get() + 1))
	end)
	corner("Clear", -50, 50, function()
		selected:set(nil)
		logs:Clear(view:get())
	end)
	corner("Editor", -160, 52, function()
		local source = code:get()
		context.OpenEditor(if string.match(source, "^%s*$") then nil else source)
	end)
	local scriptsButton
	local runSaved -- Defined with the code field
	scriptsButton = corner("Scripts", -222, 60, function()
		local function open()
			local items = {}
			for _, entry in context.Scripts.List:get() do
				table.insert(items, {
					Text = entry.Name,
					Shortcut = string.lower(view:get()),
					OnActivated = function()
						runSaved(entry)
					end,
				})
			end
			if #items == 0 then
				table.insert(items, { Text = "No saved scripts", Disabled = true })
			end
			table.insert(items, { Divider = true })
			table.insert(items, {
				Text = "Open the script editor",
				OnActivated = function()
					context.OpenEditor(nil)
				end,
			})
			Menu.open(scope, context.Overlay, {
				Items = items,
				Position = scriptsButton.AbsolutePosition + Vector2.new(0, scriptsButton.AbsoluteSize.Y + 4),
				FlipHeight = scriptsButton.AbsoluteSize.Y,
				MaxHeight = 320,
				Searchable = #items > 8,
				Width = 240,
			})
		end
		if context.Scripts.Loaded:get() then
			open()
		else
			task.spawn(function()
				context.Scripts:Load()
				if not scope:IsDestroyed() then
					open()
				end
			end)
		end
	end)

	local listArea = New(scope, "Frame", {
		BackgroundColor3 = Theme.color("Field"),
		BackgroundTransparency = 0,
		Position = UDim2.fromOffset(8, TOP),
		Parent = content,
	})
	-- Problems with the code being typed: the linter's at once, and the compiler's once typing pauses
	local lintProblems, compileProblem = State.value({}), State.value(nil)
	local problems = State.computed(scope, { lintProblems, compileProblem }, function(found, compiled)
		if not compiled then
			return found
		end
		local all = table.clone(found)
		table.insert(all, 1, compiled)
		return all
	end)
	local checkScope = scope:Child()
	scope:Add(code:onChange(function(source)
		lintProblems:set((assist:Lint(source)))
		compileProblem:set(nil)
		checkScope:Clear()
		checkScope:Add(task.delay(CHECK_DELAY, function()
			local found = assist:CheckSyntax(source, "Console")
			if code:get() == source then
				compileProblem:set(found)
			end
		end))
	end))
	-- The worst problem is described, ignoring unused locals, which are normal in a single line
	local shownProblem = State.computed(scope, { problems }, function(found)
		local worst = nil
		for _, problem in found do
			if problem.Severity == "Error" then
				return problem
			elseif not worst and problem.Severity == "Warning" and not string.find(problem.Message, "never used") then
				worst = problem
			end
		end
		return worst
	end)

	scope:Add(State.computed(scope, { selected, shownProblem }, function(entry, problem)
		return COMMAND + (if entry then DETAIL else 0) + (if problem then PROBLEM else 0)
	end):observe(function(bottom)
		listArea.Size = UDim2.new(1, -16, 1, -TOP - bottom)
	end))
	-- The height of rows depends on the size of the text, so the list is created again when that changes
	local listScope = scope:Child()
	scope:Add(textSize:observe(function(size)
		listScope:Clear()
		VirtualList(listScope, {
			Items = shown,
			RowHeight = size + 4,
			Follow = true,
			CreateRow = function(rowScope, item, container)
				Row(rowScope, item, container, {
					TextSize = size,
					Selected = selected,
					OnSelected = function(entry)
						selected:set(if selected:get() == entry then nil else entry)
					end,
				})
			end,
			Props = { Size = UDim2.fromScale(1, 1), Parent = listArea },
		})
	end))
	Label(scope, {
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.new(1, 0, 0, 20),
		Text = "Nothing to show",
		TextColor3 = Theme.color("TextDisabled"),
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = State.computed(scope, { shown }, function(entries)
			return #entries == 0
		end),
		Parent = listArea,
	})

	-- The whole message of the selected line, which can be copied from
	local detail = New(scope, "ScrollingFrame", {
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Position = State.computed(scope, { shownProblem }, function(problem)
			return UDim2.new(0, 8, 1, -COMMAND - DETAIL - (if problem then PROBLEM else 0))
		end),
		ScrollBarImageColor3 = Theme.color("Border"),
		ScrollBarThickness = 6,
		Size = UDim2.new(1, -16, 0, DETAIL),
		Visible = State.computed(scope, { selected }, function(entry)
			return entry ~= nil
		end),
		Parent = content,
	})
	New(scope, "TextBox", {
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Enum.Font.Code,
		MultiLine = true,
		Position = UDim2.fromOffset(4, 6),
		Size = UDim2.new(1, -16, 0, 0),
		Text = State.computed(scope, { selected }, function(entry)
			return if entry then string.sub(entry.Message, 1, 16000) else ""
		end),
		TextColor3 = Theme.color("Text"),
		TextEditable = false,
		TextSize = Theme.Text.Body,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = detail,
	})

	Label(scope, {
		Font = Enum.Font.Code,
		Position = UDim2.new(0, 12, 1, -COMMAND - PROBLEM + 2),
		Size = UDim2.new(1, -24, 0, PROBLEM - 2),
		Text = State.computed(scope, { shownProblem }, function(problem)
			return if problem then problem.Message else ""
		end),
		TextColor3 = State.computed(scope, { shownProblem, Theme.Mode }, function(problem)
			return Theme.color(if problem and problem.Severity == "Error" then "Danger" else "Warning"):get()
		end),
		TextSize = Theme.Text.Small,
		Visible = State.computed(scope, { shownProblem }, function(problem)
			return problem ~= nil
		end),
		Parent = content,
	})

	local box, field
	-- Asks before code is run for the first time, as the console does for anything run
	local function confirm(source, where, onConfirmed)
		if executor.Confirmed then
			onConfirmed()
			return
		end
		Dialog(scope, context.Overlay, {
			Title = `Run code on the {string.lower(where)}?`,
			Message = "Only run code that you understand and trust. It can damage your game or account.",
			-- Runs of spaces are shortened, so that they can't push the rest out of view
			Code = (string.gsub(source, "%s%s%s%s%s+", "    ")),
			SubmitText = "Run",
			OnSubmit = function()
				executor.Confirmed = true
				onConfirmed()
				return nil
			end,
		})
	end
	local function run(source, where)
		code:set("")
		task.spawn(executor.Run, executor, source, where)
		task.defer(function()
			if not scope:IsDestroyed() then
				box:CaptureFocus()
			end
		end)
	end
	runSaved = function(entry)
		local where = view:get()
		confirm(entry.Source, where, function()
			task.spawn(executor.Run, executor, entry.Source, where, `"{entry.Name}"`)
		end)
	end
	local _
	_, box, field = CodeField(scope, {
		Placeholder = "Run code  (Ctrl+Space suggests)",
		Text = code,
		Overlay = context.Overlay,
		Diagnostics = problems,
		Complete = function(source, cursor, explicit)
			return assist:Complete(source, cursor, explicit)
		end,
		OnSubmit = function()
			local source, where = code:get(), view:get()
			if string.match(source, "^%s*$") then
				return
			end
			confirm(source, where, function()
				run(source, where)
			end)
		end,
		Props = {
			Position = UDim2.new(0, 8, 1, -COMMAND + 6),
			Size = UDim2.new(1, -16, 0, COMMAND - 12),
			Parent = content,
		},
	})
	local browsed = nil -- The code that is shown from history
	scope:Add(code:onChange(function(text)
		if text ~= browsed then
			browsed = nil
			executor:StopBrowsing()
		end
	end))
	scope:Connect(UserInputService.InputBegan, function(input)
		if not box:IsFocused() or field.IsSuggesting() then
			return
		end
		local step = (input.KeyCode == Enum.KeyCode.Up and 1) or (input.KeyCode == Enum.KeyCode.Down and -1)
		if step then
			local earlier = executor:Browse(step)
			if earlier then
				browsed = earlier
				code:set(earlier)
				box.CursorPosition = #box.Text + 1
			end
		end
	end)
end
