--[[
	A single line field for code, with its syntax colored, and optionally completion and underlined diagnostics.
]]

local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")

local CompletionPopup = require(script.Parent.CompletionPopup)
local Corner = require(script.Parent.Corner)
local Highlighter = require(script.Parent.Parent.Core.Highlighter)
local New = require(script.Parent.Parent.Core.New)
local State = require(script.Parent.Parent.Core.State)
local Theme = require(script.Parent.Parent.Theme)

local COLORS = { "Keyword", "Global", "Call", "String", "Number", "Comment" }
local SEVERITY_COLORS = { Error = "Danger", Warning = "Warning", Info = "Info" }

--[[
	Options: Text (a state), Placeholder, OnSubmit, and Props applied to the container. For completion, Complete(text,
	cursor, explicit), which returns { Items, From } or nil, and Overlay, the ScreenGui showing the suggestions.
	Diagnostics is an optional state of { Severity, Start, Finish } to underline.
	Returns the container, its TextBox, and a controller with IsSuggesting(), which tells whether suggestions are
	shown, so that the arrow keys select them rather than doing anything else.
]]
return function(scope, options)
	local text = options.Text
	local diagnostics = options.Diagnostics or State.value({})
	local container = New(scope, "Frame", { BackgroundColor3 = Theme.color("Field"), BackgroundTransparency = 0 })
	for property, value in options.Props or {} do
		(container :: any)[property] = value
	end
	Corner(scope, container, "Medium", "BorderSubtle")

	local scroller = New(scope, "ScrollingFrame", {
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		Position = UDim2.fromOffset(8, 0),
		ScrollBarThickness = 0,
		ScrollingDirection = Enum.ScrollingDirection.X,
		Size = UDim2.new(1, -16, 1, 0),
		Parent = container,
	})
	local underlines = New(scope, "Frame", { Size = UDim2.fromScale(1, 1), Parent = scroller })
	local highlighted = New(scope, "TextLabel", {
		AutomaticSize = Enum.AutomaticSize.X,
		Font = Enum.Font.Code,
		RichText = true,
		Size = UDim2.fromScale(0, 1),
		TextColor3 = Theme.color("Text"),
		TextSize = Theme.Text.Body,
		Parent = scroller,
	})
	local box = New(scope, "TextBox", {
		AutomaticSize = Enum.AutomaticSize.X,
		Font = Enum.Font.Code,
		PlaceholderColor3 = Theme.color("TextDisabled"),
		PlaceholderText = options.Placeholder,
		Size = UDim2.fromScale(1, 1),
		TextColor3 = Theme.color("Text"),
		TextSize = Theme.Text.Body,
		ZIndex = 2,
		Parent = scroller,
	})
	-- Every character is equally wide
	local charWidth = TextService:GetTextSize(string.rep("M", 40), Theme.Text.Body, Enum.Font.Code, Vector2.new(1e6, 1e6)).X
		/ 40

	-- The width of text up to a byte position, as characters can take several bytes
	local function widthBefore(position: number): number
		local before = string.sub(text:get(), 1, position - 1)
		return (utf8.len(before) or #before) * charWidth
	end

	local function update()
		local colors = {}
		for _, kind in COLORS do
			colors[kind] = Theme.color(`Code{kind}`):get():ToHex()
		end
		highlighted.Text = Highlighter.format(text:get(), colors)
		-- Only the caret and placeholder are shown of the text box itself
		box.TextTransparency = if text:get() == "" then 0 else 1
	end

	local markScope = scope:Child()
	local function drawDiagnostics()
		markScope:Clear()
		local length = #text:get()
		for _, diagnostic in diagnostics:get() do
			local start = math.clamp(diagnostic.Start, 1, length + 1)
			local finish = math.clamp(diagnostic.Finish, start, math.max(start, length))
			local x = widthBefore(start)
			New(markScope, "Frame", {
				BackgroundColor3 = Theme.color(SEVERITY_COLORS[diagnostic.Severity] or "Info"),
				BackgroundTransparency = if diagnostic.Severity == "Info" then 0.5 else 0,
				Position = UDim2.new(0, x, 1, -6),
				Size = UDim2.fromOffset(math.max(charWidth, widthBefore(finish + 1) - x), 2),
				Parent = underlines,
			})
		end
	end
	scope:Add(diagnostics:onChange(drawDiagnostics))
	scope:Add(Theme.Mode:onChange(drawDiagnostics))

	-- Completion
	local suggestions = nil
	local lastCursor = 1
	local accept
	local popup = options.Overlay and CompletionPopup(scope, options.Overlay, function(item)
		accept(item)
	end)

	local function closePopup()
		suggestions = nil
		if popup then
			popup.Hide()
		end
	end

	local function suggest(explicit: boolean?)
		if not popup or not options.Complete or not box:IsFocused() then
			return
		end
		local result = options.Complete(box.Text, box.CursorPosition, explicit)
		if not result or #result.Items == 0 then
			closePopup()
			return
		end
		suggestions = result
		local x = scroller.AbsolutePosition.X - scroller.CanvasPosition.X + widthBefore(result.From)
		popup.Show(
			result.Items,
			Vector2.new(x, container.AbsolutePosition.Y + container.AbsoluteSize.Y + 2),
			Vector2.new(x, container.AbsolutePosition.Y - 2)
		)
	end

	-- Texts set by the field itself, which aren't treated as typing. The change is only seen after the text is set
	-- when signals are deferred, so a flag set around it wouldn't do.
	local expected = {}
	local function setText(value: string)
		if box.Text ~= value then
			expected[value] = true
			box.Text = value
		end
	end

	accept = function(chosen)
		local current = suggestions
		local item = chosen or (popup and popup.Selected())
		closePopup()
		if not current or not item then
			return
		end
		local cursor = if box.CursorPosition > 0 then box.CursorPosition else lastCursor
		local source = box.Text
		local replacement = item.Insert or item.Label
		local from = item.From or current.From
		setText(string.sub(source, 1, from - 1) .. replacement .. string.sub(source, cursor))
		if not box:IsFocused() then
			box:CaptureFocus()
		end
		box.CursorPosition = from + #replacement
	end

	local previous = ""
	-- Until when a tab typed by the text box is dropped, as the Tab key was already handled
	local swallowTabUntil = 0
	scope:Connect(box:GetPropertyChangedSignal("Text"), function()
		local line = string.gsub(box.Text, "[\r\n]+", " ")
		if string.find(line, "\t") then
			local cursor = box.CursorPosition
			local tab = string.find(line, "\t")
			if os.clock() < swallowTabUntil then
				swallowTabUntil = 0
				line = string.sub(line, 1, tab - 1) .. string.sub(line, tab + 1)
			end
			line = string.gsub(line, "\t", "    ")
			box.Text = line
			if cursor > tab then
				box.CursorPosition = math.min(cursor - 1, #line + 1)
			end
			return
		elseif line ~= box.Text then
			box.Text = line
			return
		end
		local old = previous
		previous = line
		text:set(line)
		if expected[line] then
			expected[line] = nil
			return
		end
		-- One character typed or erased, found by comparing the ends of the texts
		-- Suggestions follow typing a word, and erasing while they're shown
		local typed = #line == #old + 1 and string.sub(line, box.CursorPosition - 1, box.CursorPosition - 1)
		local isWord = typed and string.find(typed, "^[%w_%.:\"'%[]$")
		if isWord or (suggestions and #line == #old - 1) then
			suggest(false)
		else
			closePopup()
		end
	end)
	scope:Add(text:onChange(function(value)
		if box.Text ~= value then
			box.Text = value
		end
		update()
		drawDiagnostics()
	end))
	scope:Add(Theme.Mode:observe(update))
	scope:Connect(box:GetPropertyChangedSignal("CursorPosition"), function()
		if box.CursorPosition > 0 then
			lastCursor = box.CursorPosition
		end
		-- Keeps the caret in view
		if box.CursorPosition > 0 and #box.Text > 0 then
			local x = widthBefore(box.CursorPosition)
			local left, width = scroller.CanvasPosition.X, scroller.AbsoluteWindowSize.X
			if x < left then
				scroller.CanvasPosition = Vector2.new(x, 0)
			elseif x > left + width - 4 then
				scroller.CanvasPosition = Vector2.new(x - width + 4, 0)
			end
		end
		-- A change of the text that wasn't handled yet moved the caret, which the text's handler deals with
		if suggestions and box.Text == previous then
			local word = string.sub(box.Text, suggestions.From, box.CursorPosition - 1)
			if box.CursorPosition < suggestions.From or string.find(word, "[^%w_]") then
				closePopup()
			end
		end
	end)
	scope:Connect(box.FocusLost, function(enterPressed)
		if enterPressed and suggestions then
			-- Enter picks the suggestion rather than submitting
			accept()
			return
		elseif enterPressed then
			options.OnSubmit()
		end
		task.delay(0.4, function()
			if not box:IsFocused() and not scope:IsDestroyed() then
				closePopup()
			end
		end)
	end)
	scope:Connect(UserInputService.InputBegan, function(input)
		if input.UserInputType ~= Enum.UserInputType.Keyboard or not box:IsFocused() then
			return
		end
		local key = input.KeyCode
		if suggestions and (key == Enum.KeyCode.Up or key == Enum.KeyCode.Down) then
			popup.Move(if key == Enum.KeyCode.Up then -1 else 1)
		elseif key == Enum.KeyCode.Escape then
			closePopup()
		elseif key == Enum.KeyCode.Tab and suggestions then
			-- Handled at once, while the suggestions are still shown. A tab the text box typed first is removed,
			-- and one it types after this is dropped.
			swallowTabUntil = os.clock() + 0.3
			local cursor = box.CursorPosition
			if cursor > 1 and string.sub(box.Text, cursor - 1, cursor - 1) == "\t" then
				setText(string.sub(box.Text, 1, cursor - 2) .. string.sub(box.Text, cursor))
				box.CursorPosition = cursor - 1
				swallowTabUntil = 0
			end
			accept()
		elseif
			key == Enum.KeyCode.Space
			and (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl))
		then
			task.defer(function()
				local cursor = box.CursorPosition
				if string.sub(box.Text, cursor - 1, cursor - 1) == " " then
					setText(string.sub(box.Text, 1, cursor - 2) .. string.sub(box.Text, cursor))
					box.CursorPosition = cursor - 1
				end
				suggest(true)
			end)
		end
	end)

	return container, box, {
		IsSuggesting = function(): boolean
			return suggestions ~= nil
		end,
	}
end
