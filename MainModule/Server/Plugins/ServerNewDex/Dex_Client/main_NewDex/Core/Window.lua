--[[
	Decides which rows of a list are near enough to the view to exist. Rows all have the same height, so the
	cost doesn't depend on the length of the list. Pure: Tests/DexWindow.spec.luau runs it outside Roblox.
]]

local Window = {
	OVER = 4, -- Rows made beyond each edge of the view, so that they exist before they are scrolled to
	STEP = 4, -- Rows come and go this many at a time, so small movements change nothing
}

--- Returns the first and last row to show. The last is lower than the first if there are none.
function Window.range(count: number, rowHeight: number, top: number, view: number): (number, number)
	if count <= 0 or view <= 0 then
		return 1, 0
	end
	-- The list may have become shorter than it is scrolled
	top = math.clamp(top, 0, math.max(0, count * rowHeight - view))

	local first = math.floor(top / rowHeight) + 1 - Window.OVER
	local last = math.ceil((top + view) / rowHeight) + Window.OVER
	first = math.floor((first - 1) / Window.STEP) * Window.STEP + 1
	last = math.ceil(last / Window.STEP) * Window.STEP
	return math.max(1, first), math.min(count, last)
end

--- Returns the most rows that range can return for a view. A pool of this size never has to grow while scrolling.
function Window.capacity(rowHeight: number, view: number): number
	if view <= 0 then
		return 0
	end
	return math.ceil(view / rowHeight) + 1 + Window.OVER * 2 + Window.STEP * 2
end

--- Returns the scroll position nearest to the current one at which a row is entirely visible.
function Window.reveal(index: number, rowHeight: number, top: number, view: number): number
	local rowTop = (index - 1) * rowHeight
	if rowTop < top then
		return rowTop
	elseif rowTop + rowHeight > top + view then
		return math.max(0, rowTop + rowHeight - view)
	end
	return top
end

return Window
