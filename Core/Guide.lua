local ns = WorthPreparing
local J = ns.Journal

-- Guide mode: plans the whole trip for one dungeon (pickups, later chain steps, then the door;
-- after the run, the turn-ins), keeps the order while stops only get done, replans when new ones appear.
local G = {}
ns.Guide = G

local active -- dungeon name, also saved per character so it survives a reload or logout
local paused -- inside the guided dungeon
local plan -- { stops = ordered, finish = stop?, keys = set, total, refined, token }
local token = 0

local function stepName(step)
	return step.name or J.StepDetails(step.id).name or ("Quest " .. tostring(step.id))
end

-- "Quest: step", or "Quest: loot a Damp Note" when Blizzard gave the step the quest's own name
local function stepTitle(questName, step)
	local name = stepName(step)
	if name ~= questName then
		return questName .. ": " .. name
	end
	local details = J.StepDetails(step.id)
	local item = type(details.startItem) == "table" and details.startItem[2]
	return questName .. (item and (": loot " .. (item:match("^[AEIOUaeiou]") and "an " or "a ") .. item) or " (first part)")
end

local function rowTitle(row)
	if row.state == "after" and row.afterTitle then
		return row.afterTitle
	end
	if row.state == "turnin" then
		return "Turn in " .. (row.step and stepName(row.step) or row.name)
	end
	if row.step and J.InLog(row.step.id) and J.Finished(row.step.id) then
		return row.name .. ": turn in " .. stepName(row.step)
	end
	if row.step then
		return stepTitle(row.name, row.step)
	end
	return row.name
end

local choiceEnd = J.ChoiceEnd

-- a chain step in your log with work left outside: one stop per objective not done yet that has a spot
local function workGoals(row)
	local step = row.step
	if not (step and step.id and J.InLog(step.id)) or J.Finished(step.id) then
		return nil
	end
	local open = {}
	for _, goal in ipairs(J.StepGoals(step.id) or {}) do
		if not goal.done and goal.spot then
			open[#open + 1] = goal
		end
	end
	return open[1] and open or nil
end

local function goalTitle(row, goal)
	local progress = (goal.need and goal.need > 1) and (" (" .. (goal.have or 0) .. "/" .. goal.need .. ")") or ""
	return row.name .. ": " .. goal.name .. progress
end

-- the stops to visit, with "after" naming the stop that must come first, and the stop that ends the trip
local function buildStops(dungeon)
	local result = ns.Readiness.Evaluate(dungeon)
	local level = ns.PlayerLevel()
	local stops, byKey = {}, {}
	local function add(stop)
		if not byKey[stop.key] then
			stops[#stops + 1] = stop
			byKey[stop.key] = stop
		end
		return stop.key
	end

	-- after the run: turn-ins, and the next step of each chain that carries on outside
	if result.verdict == "turnin" or result.verdict == "after" then
		for _, row in ipairs(result.rows) do
			if row.state == "turnin" and row.target then
				add({ key = "t" .. row.quest.id, spot = row.target, title = rowTitle(row), row = row,
					questID = row.step and row.step.id or row.quest.id })
			elseif row.state == "after" then
				local spot = row.target
				if not spot and row.questWaypoint then
					spot = J.QuestPOI(row.questWaypoint, row.poiMaps)
				end
				if spot then
					add({ key = "a" .. tostring(row.afterID) .. ":" .. (row.target and (row.target.kind or "spot") or "poi"),
						spot = spot, title = rowTitle(row), row = row, questID = row.afterID })
				end
			end
		end
		return stops, nil, result
	end

	for _, row in ipairs(result.rows) do
		local goals = row.state == "missing" and workGoals(row) or nil
		if row.state == "missing" and (row.target or goals) then
			local quest = row.quest
			local firstID = row.step and row.step.id or quest.id
			local prev
			if goals then
				for _, goal in ipairs(goals) do
					prev = add({ key = "g" .. goal.key, spot = goal.spot, title = goalTitle(row, goal), row = row, questID = firstID })
				end
			else
				prev = add({ key = (row.step and "s" or "q") .. firstID .. ":" .. (row.target.kind or "pickup"),
					spot = row.target, title = rowTitle(row), row = row, questID = firstID })
			end
			if row.step and row.chainIndex then
				local chain = J.ChainOf(quest.id)
				local last = type(chain) == "table" and J.ChainPrereqEnd(quest, chain) or 0
				-- a quest done after the dungeon: plan only up to the step done inside
				local afterRun = quest.dungeonStep == false
				if afterRun then
					local insideAt
					for k = 1, last do
						local step = chain[k]
						if type(step) == "table" and step.id and J.ObjectiveInside(J.StepDetails(step.id), dungeon.name) then
							insideAt = k
						end
					end
					last = insideAt or last
				end
				local i, complete = choiceEnd(chain, row.chainIndex) + 1, true
				while i <= last do
					local step = chain[i]
					local details = type(step) == "table" and step.id and J.StepDetails(step.id)
					local need = details and tonumber(details.requires)
					local spot = details and not step.itemStep and not (need and level < need)
						and not J.PickupInside(details, dungeon.name) and J.StartSpot(step.id, details)
					if not spot then
						complete = false
						break
					end
					prev = add({ key = "s" .. step.id .. ":pickup", spot = spot, title = stepTitle(row.name, step),
						row = row, questID = step.id, afterKey = prev })
					i = choiceEnd(chain, i) + 1
				end
				local need = tonumber(quest.requires)
				if complete and not afterRun and not (need and level < need) and not J.PickupInside(quest, dungeon.name) then
					local spot = J.StartSpot(quest.id, quest)
					if spot then
						add({ key = "q" .. quest.id .. ":pickup", spot = spot, title = row.name, row = row,
							questID = quest.id, afterKey = prev })
					end
				end
			end
		end
	end

	local finish
	local door = J.EntranceSpot(dungeon)
	if door then
		finish = { key = "door", spot = door, title = dungeon.name .. " entrance", arrive = true }
	end
	return stops, finish, result
end

local function routeList()
	local list = {}
	for _, stop in ipairs(plan.stops) do
		list[#list + 1] = stop
	end
	if plan.finish then
		list[#list + 1] = plan.finish
	end
	return list
end

local function minutes(seconds)
	return math.max(1, math.floor(seconds / 60 + 0.5))
end

local function apply(previousFirst)
	local list = routeList()
	local backend = ns.Waypoints.SetRoute(list)
	local first = list[1]
	if first and first.key ~= previousFirst then
		local where = first.spot.label or ns.Waypoints.ZoneName(first.spot) or ""
		ns.Print("Next: " .. first.title .. (where ~= "" and (" (" .. where .. ")") or ""))
	end
	if not backend and first then
		ns.Print("No waypoint addon could take the route, so open the map from the list.")
	end
	ns.RefreshAll()
end

-- afterKey -> the index Route wants; a stop whose predecessor is done is free
local function order(start, stops, finish)
	local index = {}
	for i, stop in ipairs(stops) do
		index[stop.key] = i
	end
	for _, stop in ipairs(stops) do
		stop.after = stop.afterKey and index[stop.afterKey] or nil
	end
	local indices, total = ns.Route.Order(start, stops, finish and finish.spot)
	local ordered = {}
	for _, i in ipairs(indices) do
		ordered[#ordered + 1] = stops[i]
	end
	return ordered, total
end

local function replan(dungeon, stops, finish, previousFirst)
	token = token + 1
	local mine = token
	local start = ns.Route.PlayerSpot()
	local ordered, total = order(start, stops, finish)
	local keys = {}
	for _, stop in ipairs(stops) do
		keys[stop.key] = true
	end
	plan = { stops = ordered, finish = finish, keys = keys, total = total, refined = false, token = mine }
	ns.Debug.Log("guide", "planned " .. dungeon.name .. ": " .. #ordered .. " stops" .. (finish and " + entrance" or ""))
	apply(previousFirst)
	local count = #ordered + (finish and 1 or 0)
	local fetching = ns.Route.FetchTravelTimes(start, stops, finish and finish.spot, function()
		if not plan or plan.token ~= mine or active ~= dungeon.name then
			return
		end
		local firstBefore = plan.stops[1] and plan.stops[1].key or (plan.finish and plan.finish.key)
		local better, betterTotal = order(ns.Route.PlayerSpot() or start, plan.stops, plan.finish)
		plan.stops, plan.total, plan.refined = better, betterTotal, true
		apply(firstBefore)
		local left = #better + (plan.finish and 1 or 0)
		if left > 1 then
			ns.Print("Route: " .. left .. " stops, about " .. minutes(betterTotal) .. " min of travel.")
		end
	end)
	if count > 1 and not fetching then
		ns.Print("Route: " .. count .. " stops.")
	end
end

function G.Update()
	if not active then
		return
	end
	local dungeon = J.Find(active)
	if not dungeon then
		G.Stop()
		return
	end
	for _, here in ipairs((J.DungeonsForInstance())) do
		if here.name == active then
			if not paused then
				paused = true
				plan = nil
				ns.Route.CancelFetch()
				ns.Waypoints.Clear()
				ns.Print("Guide paused while you're in " .. active .. ". It carries on when you come out.")
				ns.Debug.Log("guide", "paused inside " .. active)
				ns.RefreshAll()
			end
			return
		end
	end
	paused = false

	local stops, finish, result = buildStops(dungeon)
	if #stops == 0 and not (finish and result.verdict == "ready") then
		plan = nil
		ns.Route.CancelFetch()
		ns.Waypoints.Clear()
		if result.verdict == "missing" or result.verdict == "turnin" or result.verdict == "after" then
			ns.Print(active .. ": the quests left have no known location. See the list for where they are.")
		else
			ns.Print(active .. ": nothing left to do. Guide finished.")
		end
		active = nil
		remember(nil)
		ns.RefreshAll()
		return
	end

	local list = plan and routeList()
	local previousFirst = list and list[1] and list[1].key
	-- only stops done since the plan: keep its order
	local onlyRemoved = plan ~= nil and (plan.finish and plan.finish.key) == (finish and finish.key)
	if onlyRemoved then
		for _, stop in ipairs(stops) do
			if not plan.keys[stop.key] then
				onlyRemoved = false
				break
			end
		end
	end
	if onlyRemoved then
		local fresh = {}
		for _, stop in ipairs(stops) do
			fresh[stop.key] = stop
		end
		local kept = {}
		for _, stop in ipairs(plan.stops) do
			if fresh[stop.key] then
				kept[#kept + 1] = fresh[stop.key]
			end
		end
		plan.stops, plan.finish = kept, finish
		apply(previousFirst)
		return
	end
	replan(dungeon, stops, finish, previousFirst)
end

-- WorthPreparingDB.guides[character key] = the dungeon being guided to
local function remember(name)
	local key = ns.Characters.CurrentKey()
	if key and ns.db then
		ns.db.guides = ns.db.guides or {}
		ns.db.guides[key] = name
	end
end

function G.Saved()
	local key = ns.Characters.CurrentKey()
	return key and ns.db and ns.db.guides and ns.db.guides[key] or nil
end

-- after login, once the quest log has loaded: carry on with the guide you had going
function G.ResumeSaved()
	local name = G.Saved()
	if active or not name then
		return
	end
	local dungeon = J.Find(name)
	if not dungeon then
		remember(nil)
		return
	end
	ns.Debug.Log("guide", "resumed " .. name .. " after login")
	ns.Print("Guide Me picked up where you left off: " .. name .. ". Stop Guide on its page ends it.")
	G.Start(dungeon)
end

function G.Start(dungeon)
	remember(dungeon.name)
	active, paused, plan = dungeon.name, false, nil
	G.Update()
	ns.RefreshAll()
end

function G.Stop()
	remember(nil)
	active, paused, plan = nil, false, nil
	ns.Route.CancelFetch()
	ns.Waypoints.Clear()
	ns.RefreshAll()
end

function G.Paused()
	return active ~= nil and paused
end

function G.Active()
	return active
end

function G.Target()
	return plan and routeList()[1] or nil
end

-- { stops (finish included), total seconds, refined (SPF travel times) } for the header
function G.Plan()
	if not plan then
		return nil
	end
	return { stops = routeList(), total = plan.total, refined = plan.refined }
end

-- the route number of a quest's first stop
function G.StopNumber(questID)
	if not plan then
		return nil
	end
	for i, stop in ipairs(routeList()) do
		if stop.row and stop.row.quest.id == questID then
			return i
		end
	end
end

-- a single quest's spot, outside guide mode
function G.GoTo(row)
	-- no coordinates in the journal: ask the game where this quest's objective is
	if not row.target and row.questWaypoint then
		local poi = J.QuestPOI(row.questWaypoint, row.poiMaps)
		if poi then
			poi.label = J.QuestName(row.questWaypoint)
			if not ns.Waypoints.Set(poi, rowTitle(row)) then
				ns.Waypoints.OpenMap(poi)
			end
			return
		end
		if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID and pcall(C_SuperTrack.SetSuperTrackedQuestID, row.questWaypoint) then
			ns.Print("No map spot for " .. J.QuestName(row.questWaypoint) .. " in the journal, so the game's quest tracker is pointing at it instead.")
		else
			ns.Print("No map spot for " .. J.QuestName(row.questWaypoint) .. " yet. Its objective: check the quest in your log.")
		end
		return
	end
	if not row.target then
		return
	end
	if not ns.Waypoints.Set(row.target, rowTitle(row)) then
		ns.Waypoints.OpenMap(row.target)
	end
end
