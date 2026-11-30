--[[
	A scrolling list of any length which only creates the rows near the view.

	A fixed pool of rows is re-pointed as the list scrolls: a row keeps its item until it leaves the window, and
	is only redrawn once it shows a different item. Changes are drawn at most once per frame.
]]

local Batch = require(script.Parent.Parent.Core.Batch)
local New = require(script.Parent.Parent.Core.New)
local State = require(script.Parent.Parent.Core.State)
local Theme = require(script.Parent.Parent.Theme)
local Window = require(script.Parent.Parent.Core.Window)

local function isSame(a, b): boolean
	return a == b
end

--[[
	Options:
		Items: a state holding an array, which is replaced to change it
		RowHeight: the height of every row
		CreateRow(scope, item, container): fills the container of a row with content bound to the item state,
			which is nil while the row is unused
		Equal(a, b): whether two items look the same, for lists whose items are recreated on every change
		MinWidth: an optional state of the width below which the list scrolls horizontally
		Follow: whether the list stays at its end while it is scrolled to it
		Props: applied to the ScrollingFrame
	Returns a controller with Frame, ScrollTo(index) and IndexAt(position).
]]
return function(scope, options)
	local items, rowHeight = options.Items, options.RowHeight
	local equal = options.Equal or isSame
	local minWidth = options.MinWidth or State.value(0)
	local pool = {}
	local following = options.Follow == true
	local laidOutCount, laidOutWidth, laidOutView = -1, -1, Vector2.new(-1, -1)

	local frame = New(scope, "ScrollingFrame", {
		ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
		ScrollBarImageColor3 = Theme.color("Border"),
		ScrollBarThickness = 6,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
	})
	for property, value in options.Props or {} do
		(frame :: any)[property] = value
	end

	local function setWidth(container)
		local scrolls = minWidth:get() > frame.AbsoluteWindowSize.X
		container.Size = scrolls and UDim2.fromOffset(minWidth:get(), rowHeight) or UDim2.new(1, 0, 0, rowHeight)
	end

	local function layout()
		local count, width, view = #items:get(), minWidth:get(), frame.AbsoluteWindowSize
		if count == laidOutCount and width == laidOutWidth and view == laidOutView then
			return
		end
		local widthChanged = width ~= laidOutWidth or view.X ~= laidOutView.X
		laidOutCount, laidOutWidth, laidOutView = count, width, view

		frame.CanvasSize = UDim2.fromOffset(width > view.X and width or 0, count * rowHeight)
		if widthChanged then
			for _, row in pool do
				setWidth(row.Container)
			end
		end

		-- Roblox clamps the position later, but the rows have to be chosen now
		local bottom = math.max(0, count * rowHeight - view.Y)
		local position = frame.CanvasPosition
		if position.Y > bottom or following then
			frame.CanvasPosition = Vector2.new(position.X, bottom)
		end
	end

	local function grow(capacity: number)
		while #pool < capacity do
			local item = State.value(nil)
			local container = New(scope, "Frame", { Visible = false, Parent = frame })
			setWidth(container)
			table.insert(pool, { Container = container, Item = item, Index = nil })
			options.CreateRow(scope, item, container)
		end
	end

	local function draw()
		layout()
		local list, view = items:get(), frame.AbsoluteWindowSize.Y
		local first, last = Window.range(#list, rowHeight, frame.CanvasPosition.Y, view)
		grow(math.min(Window.capacity(rowHeight, view), #list))

		-- Rows still in the window keep their place; the others are free to be re-pointed
		local placed, free = {}, {}
		for _, row in pool do
			if row.Index and row.Index >= first and row.Index <= last then
				placed[row.Index] = row
			else
				table.insert(free, row)
			end
		end
		for index = first, last do
			local row = placed[index]
			if not row then
				row = table.remove(free)
				row.Index = index
				row.Container.Position = UDim2.fromOffset(0, (index - 1) * rowHeight)
				row.Container.Visible = true
			end
			local current, item = row.Item:get(), list[index]
			if current == nil or not equal(current, item) then
				row.Item:set(item)
			end
		end
		for _, row in free do
			if row.Index then
				row.Index = nil
				row.Container.Visible = false
				row.Item:set(nil) -- Disconnects whatever the row listens to
			end
		end
	end

	local request = Batch(scope, 0, draw)
	scope:Add(items:onChange(request))
	scope:Add(minWidth:onChange(request))
	scope:Connect(frame:GetPropertyChangedSignal("AbsoluteWindowSize"), request)
	scope:Connect(frame:GetPropertyChangedSignal("CanvasPosition"), function()
		if options.Follow then
			local bottom = laidOutCount * rowHeight - frame.AbsoluteWindowSize.Y
			following = frame.CanvasPosition.Y >= bottom - rowHeight
		end
		draw() -- At once, so that fast scrolling never shows an empty area
	end)
	request()

	local controller = { Frame = frame }

	--- Scrolls the least distance needed to entirely show a row, including one that was only just added.
	function controller:ScrollTo(index: number)
		layout()
		local position = frame.CanvasPosition
		local y = Window.reveal(index, rowHeight, position.Y, frame.AbsoluteWindowSize.Y)
		frame.CanvasPosition = Vector2.new(position.X, y)
	end

	--- Returns the index of the row at a screen position, or nil.
	function controller:IndexAt(position: Vector2 | Vector3): number?
		local x, y = position.X - frame.AbsolutePosition.X, position.Y - frame.AbsolutePosition.Y
		local view = frame.AbsoluteWindowSize
		if x < 0 or y < 0 or x >= view.X or y >= view.Y then
			return nil
		end
		local index = math.floor((y + frame.CanvasPosition.Y) / rowHeight) + 1
		return if index <= #items:get() then index else nil
	end

	return controller
end
