--[[
	A multi-line code editor with syntax colors, line numbers, underlined diagnostics, a completion popup and
	keyboard shortcuts.

	Tabs are stored as four spaces, so that the colored text and the text box always line up.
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
local FONT = Enum.Font.Code
local INDENT = "    "
local PADDING = 6
local GUTTER = 46
local MAX_HIGHLIGHTED = 60000 -- Longer code is shown without colors, which would make it too long for a label
local MAX_UNDERLINES = 200
local SEVERITY_COLORS = { Error = "Danger", Warning = "Warning", Info = "Info" }
-- Lines ending in these get one more level of indentation on the next line
local OPENERS = { "then%s*$", "do%s*$", "else%s*$", "repeat%s*$", "function%s*[%w_%.:]*%s*%b()%s*$", "[{%(%[]%s*$" }

-- The parts that differ between two texts: what was removed, what was inserted, and where
local function difference(old: string, new: string): (string, string, number)
	local limit = math.min(#old, #new)
	local prefix = 0
	while prefix < limit and string.byte(old, prefix + 1) == string.byte(new, prefix + 1) do
		prefix += 1
	end
	local suffix = 0
	while
		suffix < limit - prefix
		and string.byte(old, #old - suffix) == string.byte(new, #new - suffix)
	do
		suffix += 1
	end
	return string.sub(old, prefix + 1, #old - suffix), string.sub(new, prefix + 1, #new - suffix), prefix + 1
end

-- The line, column and start of the line of a byte position
local function locate(text: string, position: number): (number, number, number)
	local line, lineStart = 1, 1
	local index = string.find(text, "\n", 1, true)
	while index and index < position do
		line += 1
		lineStart = index + 1
		index = string.find(text, "\n", index + 1, true)
	end
	return line, position - lineStart + 1, lineStart
end

local function countLines(text: string): number
	local _, count = string.gsub(text, "\n", "")
	return count + 1
end

--[[
	Options:
		Text: a state of the code, which follows typing and replaces it when set
		Diagnostics: a state of an array of { Severity, Message, Start, Finish } to underline
		Complete(text, cursor, explicit): returns { Items, From } or nil; see Core/Luau/Completion
		Overlay: the ScreenGui which shows the completion popup
		TextSize: a state of the size of the text
		OnCaret(line, column, position): called when the caret moves
		OnSave and OnRun: called by Ctrl+S, and by Ctrl+Enter or F5
		Props: applied to the container
	Returns a controller with Container, Box, Focus() and GoTo(line, column).
]]
return function(scope, options)
	local text = options.Text
	local diagnostics = options.Diagnostics or State.value({})
	local textSize = options.TextSize or State.value(Theme.Text.Body)

	local container = New(scope, "Frame", {
		BackgroundColor3 = Theme.color("Field"),
		BackgroundTransparency = 0,
		ClipsDescendants = true,
	})
	for property, value in options.Props or {} do
		(container :: any)[property] = value
	end
	Corner(scope, container, "Medium", "BorderSubtle")

	local gutter = New(scope, "Frame", {
		BackgroundColor3 = Theme.color("Surface"),
		BackgroundTransparency = 0,
		ClipsDescendants = true,
		Size = UDim2.new(0, GUTTER, 1, 0),
		Parent = container,
	})
	local gutterContent = New(scope, "Frame", { Size = UDim2.new(1, 0, 0, 0), Parent = gutter })
	local numbers = New(scope, "TextLabel", {
		Font = FONT,
		Position = UDim2.fromOffset(0, PADDING),
		Size = UDim2.new(1, -8, 1, 0),
		TextColor3 = Theme.color("TextDisabled"),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = gutterContent,
	})
	local markers = New(scope, "Frame", { Size = UDim2.fromScale(1, 1), Parent = gutterContent })

	local scroller = New(scope, "ScrollingFrame", {
		BottomImage = "rbxasset://textures/ui/Scroll/scroll-middle.png",
		Position = UDim2.fromOffset(GUTTER, 0),
		ScrollBarImageColor3 = Theme.color("Border"),
		ScrollBarThickness = 8,
		ScrollingDirection = Enum.ScrollingDirection.XY,
		Size = UDim2.new(1, -GUTTER, 1, 0),
		TopImage = "rbxasset://textures/ui/Scroll/scroll-middle.png",
		VerticalScrollBarInset = Enum.ScrollBarInset.Always,
		HorizontalScrollBarInset = Enum.ScrollBarInset.Always,
		Parent = container,
	})
	local content = New(scope, "Frame", { Parent = scroller })
	local currentLine = New(scope, "Frame", {
		BackgroundColor3 = Theme.color("Hover"),
		BackgroundTransparency = 0.5,
		Size = UDim2.new(1, 0, 0, 0),
		Visible = false,
		Parent = content,
	})
	local underlines = New(scope, "Frame", { Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = content })
	local highlighted = New(scope, "TextLabel", {
		Font = FONT,
		Position = UDim2.fromOffset(PADDING, PADDING),
		RichText = true,
		Size = UDim2.new(1, -PADDING * 2, 1, -PADDING * 2),
		TextColor3 = Theme.color("Text"),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 3,
		Parent = content,
	})
	local box = New(scope, "TextBox", {
		Font = FONT,
		MultiLine = true,
		Position = UDim2.fromOffset(PADDING, PADDING),
		Size = UDim2.new(1, -PADDING * 2, 1, -PADDING * 2),
		TextColor3 = Theme.color("Text"),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 4,
		Parent = content,
	})
	scope:Add(textSize:observe(function(size)
		numbers.TextSize = size
		highlighted.TextSize = size
		box.TextSize = size
	end))

	-- Width of a character and height of a line, as the font is monospaced
	local charWidth, lineHeight = 8, 16
	local function measure()
		local size = textSize:get()
		local huge = Vector2.new(1e6, 1e6)
		charWidth = TextService:GetTextSize(string.rep("M", 40), size, FONT, huge).X / 40
		lineHeight = TextService:GetTextSize("M\nM", size, FONT, huge).Y - TextService:GetTextSize("M", size, FONT, huge).Y
	end
	measure()

	local function pixelOf(source: string, position: number): Vector2
		local line, _, lineStart = locate(source, position)
		local prefix = string.sub(source, lineStart, position - 1)
		local width = (utf8.len(prefix) or #prefix) * charWidth
		return Vector2.new(PADDING + width, PADDING + (line - 1) * lineHeight)
	end

	-- Underlines and gutter markers for diagnostics
	local markScope = scope:Child()
	local function drawDiagnostics()
		markScope:Clear()
		local source = box.Text
		local marked = {}
		for index, diagnostic in diagnostics:get() do
			if index > MAX_UNDERLINES then
				break
			end
			local start = math.clamp(diagnostic.Start, 1, #source + 1)
			local line, _, lineStart = locate(source, start)
			local lineEnd = string.find(source, "\n", lineStart, true) or (#source + 1)
			local finish = math.clamp(diagnostic.Finish, start, math.max(start, lineEnd - 1))
			local from = pixelOf(source, start)
			local underlined = string.sub(source, start, finish)
			local width = math.max(charWidth, (utf8.len(underlined) or #underlined) * charWidth)
			local color = Theme.color(SEVERITY_COLORS[diagnostic.Severity] or "Info")
			New(markScope, "Frame", {
				BackgroundColor3 = color,
				BackgroundTransparency = if diagnostic.Severity == "Info" then 0.5 else 0,
				Position = UDim2.fromOffset(from.X, from.Y + lineHeight - 2),
				Size = UDim2.fromOffset(width, 2),
				Parent = underlines,
			})
			-- The gutter shows the worst problem of each line
			local rank = if diagnostic.Severity == "Error" then 3 elseif diagnostic.Severity == "Warning" then 2 else 1
			if (marked[line] or 0) < rank then
				marked[line] = rank
				New(markScope, "Frame", {
					BackgroundColor3 = color,
					Position = UDim2.fromOffset(2, PADDING + (line - 1) * lineHeight + 2),
					Size = UDim2.fromOffset(3, lineHeight - 4),
					ZIndex = rank,
					Parent = markers,
				})
			end
		end
	end
	scope:Add(diagnostics:onChange(drawDiagnostics))

	local lineCount = 0
	local function layout()
		local source = box.Text
		local lines = countLines(source)
		if lines ~= lineCount then
			lineCount = lines
			local list = table.create(lines)
			for index = 1, lines do
				list[index] = tostring(index)
			end
			numbers.Text = table.concat(list, "\n")
		end
		local window = scroller.AbsoluteWindowSize
		local width = math.max(window.X, box.TextBounds.X + PADDING * 2 + charWidth * 2)
		local height = math.max(window.Y, lines * lineHeight + PADDING * 2 + lineHeight)
		content.Size = UDim2.fromOffset(width, height)
		scroller.CanvasSize = UDim2.fromOffset(width, height)
		gutterContent.Size = UDim2.new(1, 0, 0, height)
	end
	scope:Connect(scroller:GetPropertyChangedSignal("CanvasPosition"), function()
		gutterContent.Position = UDim2.fromOffset(0, -scroller.CanvasPosition.Y)
	end)
	scope:Connect(scroller:GetPropertyChangedSignal("AbsoluteWindowSize"), layout)

	local function paint()
		local source = box.Text
		if #source > MAX_HIGHLIGHTED then
			highlighted.Text = ""
			box.TextTransparency = 0
			return
		end
		local colors = {}
		for _, kind in COLORS do
			colors[kind] = Theme.color(`Code{kind}`):get():ToHex()
		end
		highlighted.Text = Highlighter.format(source, colors)
		-- Only the caret and selection of the text box itself are shown
		box.TextTransparency = 1
	end
	scope:Add(Theme.Mode:onChange(function()
		paint()
		drawDiagnostics()
	end))
	scope:Add(textSize:onChange(function()
		measure()
		lineCount = 0
		layout()
		drawDiagnostics()
	end))

	-- Scrolls so that the caret is visible, and marks its line
	local function followCaret()
		local position = box.CursorPosition
		if position < 1 then
			currentLine.Visible = false
			return
		end
		local source = box.Text
		local pixel = pixelOf(source, position)
		currentLine.Visible = true
		currentLine.Position = UDim2.fromOffset(0, pixel.Y)
		currentLine.Size = UDim2.new(1, 0, 0, lineHeight)

		local canvas, window = scroller.CanvasPosition, scroller.AbsoluteWindowSize
		local x, y = canvas.X, canvas.Y
		if pixel.X < x + PADDING then
			x = math.max(0, pixel.X - PADDING - charWidth * 4)
		elseif pixel.X > x + window.X - charWidth * 2 then
			x = pixel.X - window.X + charWidth * 4
		end
		if pixel.Y < y then
			y = pixel.Y - PADDING
		elseif pixel.Y + lineHeight > y + window.Y then
			y = pixel.Y + lineHeight + PADDING - window.Y
		end
		scroller.CanvasPosition = Vector2.new(math.max(0, x), math.max(0, y))

		if options.OnCaret then
			local line, column = locate(source, position)
			options.OnCaret(line, column, position)
		end
	end

	-- Completion popup
	local suggestions = nil -- { Items, From } while the popup is open
	local lastCursor = 1 -- Where the caret was before the editor lost focus
	local accept
	local popup = CompletionPopup(scope, options.Overlay, function(item)
		accept(item)
	end)

	local function closePopup()
		suggestions = nil
		popup.Hide()
	end

	local function suggest(explicit: boolean?)
		if not options.Complete or not box:IsFocused() then
			closePopup()
			return
		end
		local result = options.Complete(box.Text, box.CursorPosition, explicit)
		if not result or #result.Items == 0 then
			closePopup()
			return
		end
		suggestions = result
		local caret = pixelOf(box.Text, result.From)
		local origin = scroller.AbsolutePosition - scroller.CanvasPosition
		popup.Show(
			result.Items,
			origin + caret + Vector2.new(0, lineHeight + 2),
			origin + caret - Vector2.new(0, 2)
		)
	end

	-- Texts set by the editor itself, which aren't treated as typing. The change is only seen after the text is set
	-- when signals are deferred, so a flag set around it wouldn't do.
	local expected = {}
	local function setText(value: string)
		if box.Text ~= value then
			expected[value] = true
			box.Text = value
		end
	end

	-- Replaces text and puts the caret after the replacement, as one change
	local function replace(from: number, to: number, replacement: string)
		local source = box.Text
		setText(string.sub(source, 1, from - 1) .. replacement .. string.sub(source, to))
		box.CursorPosition = from + #replacement
	end

	accept = function(chosen)
		local current = suggestions
		local item = chosen or popup.Selected()
		closePopup()
		if not current or not item then
			return
		end
		-- A click takes the focus away, which hides the caret
		local cursor = if box.CursorPosition > 0 then box.CursorPosition else lastCursor
		replace(item.From or current.From, cursor, item.Insert or item.Label)
		if not box:IsFocused() then
			cursor = box.CursorPosition
			box:CaptureFocus()
			box.CursorPosition = cursor
		end
	end

	-- Typing
	local previousText = ""
	-- Until when a tab typed by the text box is dropped, as the Tab key was already handled
	local swallowTabUntil = 0
	local function onTextChanged()
		local source = box.Text
		local removed, inserted, at = difference(previousText, source)
		if string.find(source, "[\t\r]") then
			-- Tabs become spaces and carriage returns are dropped, keeping the caret where it was
			local cursor = box.CursorPosition
			local before = string.sub(source, 1, math.max(0, cursor - 1))
			if os.clock() < swallowTabUntil and string.find(before, "\t") then
				swallowTabUntil = 0
				local tab = string.find(before, "\t[^\t]*$")
				source = string.sub(source, 1, tab - 1) .. string.sub(source, tab + 1)
				before = string.sub(before, 1, tab - 1) .. string.sub(before, tab + 1)
			end
			local fixedBefore = string.gsub(string.gsub(before, "\r", ""), "\t", INDENT)
			local fixed = string.gsub(string.gsub(source, "\r", ""), "\t", INDENT)
			box.Text = fixed
			if cursor > 0 then
				box.CursorPosition = #fixedBefore + 1
			end
			return -- Changing the text runs this again
		end

		local old = previousText
		previousText = source
		text:set(source)
		paint()
		layout()

		if expected[source] then
			expected[source] = nil
			return
		end
		if inserted == "\n" and removed == "" then
			if suggestions then
				-- Enter picks the suggestion rather than starting a line
				setText(old)
				box.CursorPosition = at
				accept()
				return
			elseif UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl) then
				setText(old)
				box.CursorPosition = at
				return -- Ctrl+Enter runs instead
			end
			-- Keeps the indentation of the line, and indents after the start of a block
			local _, _, lineStart = locate(source, at)
			local line = string.sub(source, lineStart, at - 1)
			local indentation = string.match(line, "^[ ]*")
			for _, pattern in OPENERS do
				if string.find(line, pattern) then
					indentation ..= INDENT
					break
				end
			end
			if indentation ~= "" then
				replace(at + 1, at + 1, indentation)
			end
			closePopup()
			return
		end

		-- Suggestions follow typing a word, and erasing while they're shown
		local typedWord = removed == "" and #inserted == 1 and string.find(inserted, "[%w_%.:\"'%[]")
		if typedWord or (suggestions and inserted == "" and #removed == 1) then
			suggest(false)
		else
			closePopup()
		end
	end
	scope:Connect(box:GetPropertyChangedSignal("Text"), onTextChanged)
	-- Where the caret is put back to after the arrow keys moved it while choosing a suggestion
	local navigatingTo = nil
	scope:Connect(box:GetPropertyChangedSignal("CursorPosition"), function()
		if navigatingTo then
			if box.CursorPosition == navigatingTo then
				navigatingTo = nil
			end
			return -- The text box moved the caret to another line, which shouldn't close the suggestions
		end
		if box.CursorPosition > 0 then
			lastCursor = box.CursorPosition
		end
		followCaret()
		-- While a change of the text hasn't been handled, the caret moved because of it, which the text's handler
		-- deals with. Signals may be deferred, so this can run first.
		if suggestions and box.Text == previousText then
			-- The caret left the word being completed
			local cursor = box.CursorPosition
			local word = string.sub(box.Text, suggestions.From, cursor - 1)
			if cursor < suggestions.From or string.find(word, "[^%w_]") then
				closePopup()
			end
		end
	end)
	scope:Connect(box.FocusLost, function()
		-- Clicking a suggestion takes the focus before the click is complete
		task.delay(0.4, function()
			if not box:IsFocused() and not scope:IsDestroyed() then
				closePopup()
			end
		end)
	end)

	local function toggleComment()
		local source = box.Text
		local cursor = box.CursorPosition
		local anchor = if box.SelectionStart > 0 then box.SelectionStart else cursor
		local first, last = math.min(anchor, cursor), math.max(anchor, cursor)
		local _, _, start = locate(source, first)
		local finish = string.find(source, "\n", last, true) or (#source + 1)
		local block = string.sub(source, start, finish - 1)
		local commented = true
		for line in string.gmatch(block .. "\n", "([^\n]*)\n") do
			if string.find(line, "%S") and not string.find(line, "^%s*%-%-") then
				commented = false
			end
		end
		local changed = string.gsub(block .. "\n", "([^\n]*)\n", function(line)
			if not string.find(line, "%S") then
				return line .. "\n"
			elseif commented then
				return string.gsub(line, "^(%s*)%-%- ?", "%1", 1) .. "\n"
			end
			return (string.gsub(line, "^(%s*)", "%1-- ", 1)) .. "\n"
		end)
		changed = string.sub(changed, 1, -2)
		replace(start, finish, changed)
	end

	local function controlHeld(): boolean
		return UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
			or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
			or UserInputService:IsKeyDown(Enum.KeyCode.LeftMeta)
	end

	scope:Connect(UserInputService.InputBegan, function(input)
		if input.UserInputType ~= Enum.UserInputType.Keyboard or not box:IsFocused() then
			return
		end
		local key = input.KeyCode
		if suggestions and (key == Enum.KeyCode.Up or key == Enum.KeyCode.Down) then
			-- The text box moves the caret too, so it is put back
			local cursor = box.CursorPosition
			navigatingTo = cursor
			popup.Move(if key == Enum.KeyCode.Up then -1 else 1)
			task.defer(function()
				box.CursorPosition = cursor
			end)
			task.delay(0.1, function()
				-- In case the caret didn't move, so there was nothing to put back
				if navigatingTo == cursor then
					navigatingTo = nil
				end
			end)
		elseif key == Enum.KeyCode.Escape then
			closePopup()
		elseif key == Enum.KeyCode.Tab then
			-- Handled at once, while the suggestions are still shown. Whether and when the text box types a tab
			-- itself varies, so one typed before this is removed, and one typed after it is dropped.
			swallowTabUntil = os.clock() + 0.3
			local cursor = box.CursorPosition
			if cursor > 1 and string.sub(box.Text, cursor - 1, cursor - 1) == "\t" then
				replace(cursor - 1, cursor, "")
				cursor -= 1
				swallowTabUntil = 0
			end
			if suggestions then
				accept()
			else
				replace(cursor, cursor, INDENT)
			end
		elseif key == Enum.KeyCode.F5 then
			if options.OnRun then
				options.OnRun()
			end
		elseif controlHeld() then
			if key == Enum.KeyCode.Space then
				task.defer(function()
					-- Removes the space the text box typed
					local cursor = box.CursorPosition
					if string.sub(box.Text, cursor - 1, cursor - 1) == " " then
						replace(cursor - 1, cursor, "")
					end
					suggest(true)
				end)
			elseif key == Enum.KeyCode.S and options.OnSave then
				options.OnSave()
			elseif (key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter) and options.OnRun then
				options.OnRun()
			elseif key == Enum.KeyCode.Slash then
				task.defer(function()
					local cursor = box.CursorPosition
					if string.sub(box.Text, cursor - 1, cursor - 1) == "/" then
						replace(cursor - 1, cursor, "")
					end
					toggleComment()
				end)
			end
		end
	end)

	scope:Add(text:observe(function(value)
		-- Code given from outside, such as another script being opened
		if box.Text ~= value then
			closePopup()
			expected[value] = true
			box.Text = value
		end
	end))
	previousText = box.Text
	paint()
	layout()
	drawDiagnostics()

	return {
		Container = container,
		Box = box,
		--- Focuses the editor, keeping the caret where it was.
		Focus = function()
			local cursor = box.CursorPosition
			box:CaptureFocus()
			if cursor > 0 then
				box.CursorPosition = cursor
			end
		end,
		--- Moves the caret to a line and column and focuses the editor.
		GoTo = function(line: number, column: number?)
			local source = box.Text
			local position = 1
			for _ = 2, line do
				local newline = string.find(source, "\n", position, true)
				if not newline then
					break
				end
				position = newline + 1
			end
			box:CaptureFocus()
			box.CursorPosition = position + (column or 1) - 1
		end,
	}
end
