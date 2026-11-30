--[[
	Combines any number of requests into a single run, so that a burst of changes is only drawn once.
	Pure: Tests/DexWindow.spec.luau runs it outside Roblox.
]]

--[[
	Returns a function which requests a run. The first request runs at the end of the frame, and later ones no
	sooner than the interval after the previous run. If runs are slow, the interval grows so that they take up
	at most a tenth of the time.
]]
return function(scope, interval: number, run: () -> ())
	local scheduled, stopped, lastRun, cost = false, false, -math.huge, 0
	scope:Add(function()
		stopped = true
	end)

	return function()
		if scheduled or stopped then
			return
		end
		scheduled = true
		local function fire()
			scheduled = false -- First, so that changes made by the run itself aren't lost
			if not stopped then
				local started = os.clock()
				lastRun = started
				run()
				lastRun = os.clock()
				cost = lastRun - started
			end
		end
		local remaining = math.max(interval, if cost > 0.005 then cost * 10 else 0) - (os.clock() - lastRun)
		if remaining > 0 then
			task.delay(remaining, fire)
		else
			task.defer(fire)
		end
	end
end
