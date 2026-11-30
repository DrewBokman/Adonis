--[[
	Splits Luau code into tokens with their positions, for linting and completion.
	Pure: Tests/DexScriptEditor.spec.luau runs it outside Roblox.

	A token is { Kind, Text, Start, Finish, Line, Column, Unfinished? }. Kind is one of "Name", "Keyword", "Number",
	"String", "Comment" or "Symbol". Whitespace isn't a token. Start and Finish are byte positions in the source, Line
	and Column count from 1. Unfinished is set on strings and comments that reach the end of the code without being
	closed. Interpolated strings are split into String tokens and the tokens of the expressions between their braces;
	OpensExpression is set on a part of such a string which ends with the brace that starts an expression.
]]

local Lexer = {}

--- Words that can't be used as names. continue, type and export are contextual in Luau, but only continue is
--- treated as a keyword, as it can't be told apart otherwise and is rarely used as a name.
Lexer.Keywords = {}
for word in
	string.gmatch(
		"and break continue do else elseif end false for function if in local nil not or repeat return then true until while",
		"%a+"
	)
do
	Lexer.Keywords[word] = true
end

-- Symbols of several characters, longest first so that they're matched before their prefixes
local SYMBOLS = { "...", "..=", "//=", "..", "==", "~=", "<=", ">=", "+=", "-=", "*=", "/=", "%=", "^=", "//", "->", "::", "!=", "&&", "||" }

--- Returns the tokens of the source.
function Lexer.tokenize(source: string)
	local tokens = {}
	local position, line, lineStart = 1, 1, 1
	local length = #source
	-- Depth of braces within each interpolated string that is open, innermost last
	local templates = {}

	local function add(kind, finish, unfinished)
		local text = string.sub(source, position, finish)
		local token = {
			Kind = kind,
			Text = text,
			Start = position,
			Finish = finish,
			Line = line,
			Column = position - lineStart + 1,
			Unfinished = unfinished or nil,
		}
		table.insert(tokens, token)
		-- Strings and comments may span lines
		for newline in string.gmatch(text, "()\n") do
			line += 1
			lineStart = position + newline
		end
		position = finish + 1
		return token
	end

	-- Reads an interpolated string from the position, which is at a backtick or at the brace which ends an
	-- expression. Adds it as a String token and returns whether an expression follows.
	local function readTemplate()
		local index = position + 1
		while index <= length do
			local character = string.sub(source, index, index)
			if character == "\\" then
				index += 2
			elseif character == "`" then
				add("String", index)
				return false
			elseif character == "{" then
				add("String", index).OpensExpression = true
				return true
			else
				index += 1
			end
		end
		add("String", length, true)
		return false
	end

	while position <= length do
		local character = string.sub(source, position, position)
		if character == "\n" then
			position += 1
			line += 1
			lineStart = position
		elseif string.find(character, "^%s") then
			position += 1
		elseif string.sub(source, position, position + 1) == "--" then
			local equals = string.match(source, "^%-%-%[(=*)%[", position)
			if equals then
				local _, finish = string.find(source, `]{equals}]`, position, true)
				add("Comment", finish or length, finish == nil)
			else
				local newline = string.find(source, "\n", position, true)
				add("Comment", if newline then newline - 1 else length)
			end
		elseif string.match(source, "^%[=*%[", position) then
			local equals = string.match(source, "^%[(=*)%[", position)
			local _, finish = string.find(source, `]{equals}]`, position, true)
			add("String", finish or length, finish == nil)
		elseif character == '"' or character == "'" then
			local index, finish = position + 1, nil
			while index <= length do
				local current = string.sub(source, index, index)
				if current == "\\" then
					-- \z skips the following whitespace, including line breaks
					index += 2
				elseif current == character then
					finish = index
					break
				elseif current == "\n" then
					break
				else
					index += 1
				end
			end
			add("String", finish or (index - 1), finish == nil)
		elseif character == "`" then
			if readTemplate() then
				table.insert(templates, 0)
			end
		elseif string.find(character, "%d") or (character == "." and string.find(source, "^%.%d", position)) then
			local _, finish = string.find(source, "^0[xXbB][%x_]*", position)
			if not finish then
				_, finish = string.find(source, "^[%d_]*%.?[%d_]*", position)
				local _, exponent = string.find(source, "^[eE][%+%-]?[%d_]+", finish + 1)
				finish = exponent or finish
			end
			add("Number", finish)
		elseif string.find(character, "[%a_]") then
			local _, finish = string.find(source, "^[%w_]+", position)
			local word = string.sub(source, position, finish)
			add(if Lexer.Keywords[word] then "Keyword" else "Name", finish)
		elseif character == "}" and #templates > 0 and templates[#templates] == 0 then
			table.remove(templates)
			if readTemplate() then
				table.insert(templates, 0)
			end
		else
			local finish = position
			for _, symbol in SYMBOLS do
				if string.sub(source, position, position + #symbol - 1) == symbol then
					finish = position + #symbol - 1
					break
				end
			end
			if #templates > 0 then
				if character == "{" then
					templates[#templates] += 1
				elseif character == "}" then
					templates[#templates] -= 1
				end
			end
			add("Symbol", finish)
		end
	end
	return tokens
end

--- Returns the line and column of a byte position.
function Lexer.locate(source: string, position: number): (number, number)
	local line, lineStart = 1, 1
	for newline in string.gmatch(string.sub(source, 1, position - 1), "()\n") do
		line += 1
		lineStart = newline + 1
	end
	return line, position - lineStart + 1
end

return Lexer
