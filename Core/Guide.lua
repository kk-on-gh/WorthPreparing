local ns = WorthPreparing
local J = ns.Journal

-- Guide mode: plans the whole trip for one dungeon (pickups, later chain steps, then the door;
-- after the run, the turn-ins), keeps the order while stops only get done, replans when new ones appear.
local G = {}
ns.Guide = G

local active -- dungeon name, also saved per character so it survives a reload or logout
local pausedIn -- the dungeon you're in while the guide waits, nil outside
local plan -- { stops = ordered, finish = stop?, keys = set, total, refined, token }
local token = 0

local done = 0 -- stops finished this trip, for "Stop 4 of 5"
local skipped = {} -- dungeon quest id -> its name: left out of this trip (Skip)
local skippedStops = 0 -- stops those skips are hiding right now

-- WorthPreparingDB.guides[character key] = the dungeon being guided to; guideDone = its progress
local function remember(name)
	local key = ns.Characters.CurrentKey()
	if key and ns.db then
		ns.db.guides = ns.db.guides or {}
		ns.db.guides[key] = name
		ns.db.guideDone = ns.db.guideDone or {}
		ns.db.guideDone[key] = name and done or nil
		ns.db.guideSkipped = ns.db.guideSkipped or {}
		ns.db.guideSkipped[key] = name and next(skipped) and skipped or nil
	end
end

local function saveDone()
	local key = ns.Characters.CurrentKey()
	if key and ns.db and ns.db.guides and ns.db.guides[key] then
		ns.db.guideDone = ns.db.guideDone or {}
		ns.db.guideDone[key] = done
	end
end

function G.Saved()
	local key = ns.Characters.CurrentKey()
	return key and ns.db and ns.db.guides and ns.db.guides[key] or nil
end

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

-- a stop at the quest's hand-in because nothing marks where its objective is
local function handInTitle(row, base)
	local who = type(row.handInTo) == "string" and row.handInTo:match("^([^,]+)") or "its quest giver"
	return base .. " (hand in to " .. who .. " once it's done)"
end

-- an objective stop: a sword when it's all killing
local function objectiveKind(questID, details)
	return J.IsKill(questID, details) and "kill" or "objective"
end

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
	return row.name .. ": " .. goal.name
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
				add({ key = "t" .. row.quest.id, spot = row.target, title = rowTitle(row), row = row, kind = "turnin",
					questID = row.step and row.step.id or row.quest.id })
			elseif row.state == "after" then
				local spot = row.target
				if not spot and row.questWaypoint then
					spot = J.QuestPOI(row.questWaypoint, row.poiMaps)
				end
				local handIn = not spot and row.handIn
				spot = spot or handIn
				if spot then
					add({ key = "a" .. tostring(row.afterID) .. ":" .. (row.target and (row.target.kind or "spot") or (handIn and "hand" or "poi")),
						spot = spot, title = handIn and handInTitle(row, rowTitle(row)) or rowTitle(row), row = row, questID = row.afterID,
						kind = handIn and "turnin" or (row.afterKind == "objective" or not row.afterKind)
							and objectiveKind(row.afterID, row.afterDetails or J.StepDetails(row.afterID))
							or row.afterKind })
				end
			end
		end
		return stops, nil, result
	end

	-- the things to grab next to a quest giver, after picking the quest up
	local function itemStops(quest, title, afterKey)
		local items = J.InLog(quest.id) and J.MissingRouteItems(quest) or (not J.TurnedIn(quest.id) and J.RoutePickups(quest)) or {}
		for _, item in ipairs(items) do
			if J.ItemCount(item.itemID) < item.count then
				add({ key = "i" .. item.itemID, spot = item.spot, questID = quest.id, kind = "item",
					title = title .. ": pick up the " .. item.name .. (item.count > 1 and (" (" .. J.ItemCount(item.itemID) .. "/" .. item.count .. ")") or ""),
					afterKey = afterKey })
			end
		end
	end

	for _, row in ipairs(result.rows) do
		local goals = row.state == "missing" and workGoals(row) or nil
		-- no spot in the journal: where the game's own map marks it; without either, nothing to plan for this one
		local poi = row.state == "missing" and not row.target and not goals and row.questWaypoint
			and J.QuestPOI(row.questWaypoint, row.poiMaps) or nil
		local handIn = row.state == "missing" and not row.target and not goals and not poi and row.handIn or nil
		if row.routeItems then
			itemStops(row.quest, row.name)
		elseif row.state == "missing" and (row.target or goals or poi or handIn) then
			local quest = row.quest
			local firstID = row.step and row.step.id or quest.id
			local prev
			if goals then
				for _, goal in ipairs(goals) do
					prev = add({ key = "g" .. goal.key, spot = goal.spot, title = goalTitle(row, goal), row = row, questID = firstID,
						goal = goal, kind = goal.item and "item" or objectiveKind(firstID, J.StepDetails(firstID)) })
				end
			else
				local target = row.target or poi or handIn
				local kind = row.target and row.target.kind or (handIn and "turnin") or "objective"
				prev = add({ key = (row.step and "s" or "q") .. firstID .. ":" .. (row.target and (kind or "pickup") or (handIn and "hand" or "poi")),
					spot = target, title = handIn and handInTitle(row, rowTitle(row)) or rowTitle(row), row = row, questID = firstID,
					kind = kind == "turnin" and "turnin"
						or kind == "objective" and objectiveKind(firstID, row.step and J.StepDetails(firstID) or quest)
						or (row.routeItems and "item") or "pickup" })
				if not row.step then
					itemStops(quest, row.name, prev)
				end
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
						row = row, questID = step.id, afterKey = prev, kind = "pickup" })
					i = choiceEnd(chain, i) + 1
				end
				local need = tonumber(quest.requires)
				if complete and not afterRun and not (need and level < need) and not J.PickupInside(quest, dungeon.name) then
					local spot = J.StartSpot(quest.id, quest)
					if spot then
						local key = add({ key = "q" .. quest.id .. ":pickup", spot = spot, title = row.name, row = row,
							questID = quest.id, afterKey = prev, kind = "pickup" })
						itemStops(quest, row.name, key)
					end
				end
			end
		end
	end

	local finish
	local door = J.EntranceSpot(dungeon)
	if door then
		finish = { key = "door", spot = door, title = dungeon.name .. " entrance", arrive = true, kind = "entrance" }
	end
	return stops, finish, result
end

-- every stop belongs to one dungeon quest: skipping one skips that quest's whole thread
local function stopQuest(stop)
	return stop.row and stop.row.quest and stop.row.quest.id or stop.questID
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
		if first.arrive and skippedStops > 0 then
			ns.Print("Everything else for " .. active .. " is done or skipped. The next stop is the entrance itself."
				.. " Stop Guide if you're not running it now.")
		elseif first.arrive then
			-- prepping's done: easy to miss and ride on to the door on autopilot
			ns.Print(ns.ColorText("You're ready for " .. active .. "!", ns.COLORS.ready)
				.. " The next stop is the entrance itself. Stop Guide if you're not running it now.")
		else
			ns.Print("Next: " .. first.title .. (where ~= "" and (" (" .. where .. ")") or ""))
		end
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
	local matches, instance = J.DungeonsForInstance()
	if instance then
		local guided = false
		for _, here in ipairs(matches) do
			if here.name == active then
				guided = true
			end
		end
		local place = guided and active or instance
		if pausedIn ~= place then
			-- only the guided dungeon finishes the run
			if guided and plan and plan.finish then
				done = done + 1
				saveDone()
			end
			pausedIn = place
			plan = nil
			ns.Route.CancelFetch()
			ns.Waypoints.Clear()
			ns.Print("Guide paused while you're in " .. place .. ". It carries on when you come out.")
			ns.Debug.Log("guide", "paused inside " .. place)
			ns.RefreshAll()
		end
		return
	end
	pausedIn = nil

	local stops, finish, result = buildStops(dungeon)
	-- stops that dropped out since the last plan are done (skipped ones aren't: they're still there)
	if plan then
		local now = {}
		for _, stop in ipairs(stops) do
			now[stop.key] = true
		end
		for _, stop in ipairs(plan.stops) do
			if not now[stop.key] then
				done = done + 1
			end
		end
		saveDone()
	end
	-- leave out what you skipped; with nothing else left before the run, on to the door
	local kept = {}
	skippedStops = 0
	for _, stop in ipairs(stops) do
		if skipped[stopQuest(stop)] then
			skippedStops = skippedStops + 1
		else
			kept[#kept + 1] = stop
		end
	end
	stops = kept
	local goAnyway = skippedStops > 0 and result.verdict == "missing"
	if #stops == 0 and not (finish and (result.verdict == "ready" or goAnyway)) then
		plan = nil
		ns.Route.CancelFetch()
		ns.Waypoints.Clear()
		if skippedStops > 0 then
			ns.Print(active .. ": nothing left but what you skipped. Guide finished.")
		elseif result.verdict == "missing" or result.verdict == "turnin" or result.verdict == "after" then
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
		-- against what's in the plan now: a skip trims it, and undoing must bring those back
		local current = {}
		for _, stop in ipairs(plan.stops) do
			current[stop.key] = true
		end
		for _, stop in ipairs(stops) do
			if not current[stop.key] then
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
	-- finished while you were away: just forget it
	local stops, finish, result = buildStops(dungeon)
	if #stops == 0 and not (finish and result.verdict == "ready") then
		remember(nil)
		ns.Debug.Log("guide", name .. " had nothing left at login, forgotten")
		return
	end
	ns.Debug.Log("guide", "resumed " .. name .. " after login")
	local key = ns.Characters.CurrentKey()
	local resumeDone = ns.db.guideDone and ns.db.guideDone[key] or 0
	local resumeSkipped = ns.db.guideSkipped and ns.db.guideSkipped[key] or nil
	ns.Print("Guide Me picked up where you left off: " .. name .. ". Stop Guide on its page ends it.")
	G.Start(dungeon, resumeDone, resumeSkipped)
end

function G.Start(dungeon, resumeDone, resumeSkipped)
	done, skipped, skippedStops = resumeDone or 0, resumeSkipped or {}, 0
	remember(dungeon.name)
	active, pausedIn, plan = dungeon.name, nil, nil
	G.Update()
	ns.RefreshAll()
end

function G.Stop()
	remember(nil)
	active, pausedIn, plan, done, skipped, skippedStops = nil, nil, nil, 0, {}, 0
	ns.Route.CancelFetch()
	ns.Waypoints.Clear()
	ns.RefreshAll()
end

function G.Paused()
	return active ~= nil and pausedIn ~= nil
end

-- the dungeon you're in while paused (any dungeon, not only the guided one)
function G.PausedIn()
	return active and pausedIn
end

function G.Active()
	return active
end

-- what kind of stop, as an icon: ! to pick up, ? to turn in, a bag to collect, a sword to kill, a map to go and do
local ICON_PATH = "Interface\\AddOns\\WorthPreparing\\Media\\Icons\\"
local ICONS = {
	pickup = ICON_PATH .. "Pickup.png",
	turnin = ICON_PATH .. "Turnin.png",
	item = ICON_PATH .. "Bag.png",
	kill = ICON_PATH .. "Sword.png",
	objective = ICON_PATH .. "Pin.png",
	entrance = ICON_PATH .. "Portal.png",
}

function G.StopIcon(stop)
	return stop and ICONS[stop.kind or "pickup"] or ICONS.objective
end

-- { index, total, skipped } across the whole trip (finished and skipped stops included), or nil
function G.Progress()
	if not plan then
		return nil
	end
	local left = #routeList()
	local count = 0
	for _ in pairs(skipped) do
		count = count + 1
	end
	return { index = done + skippedStops + 1, total = done + skippedStops + left, skipped = count }
end

-- the door is next with nothing skipped: really ready
function G.ReadyForDoor()
	return G.NextIsEntrance() and skippedStops == 0
end

-- the next stop can be skipped: anything but the door, while not paused
function G.CanSkip()
	local first = not pausedIn and plan and routeList()[1] or nil
	return first ~= nil and first.arrive ~= true
end

-- Skip: leave the next stop's quest out of this trip (its later steps, items and turn-in too)
function G.SkipNext()
	if not G.CanSkip() then
		return
	end
	local first = routeList()[1]
	local id = stopQuest(first)
	if not id then
		return
	end
	skipped[id] = (first.row and first.row.name) or J.QuestName(id)
	remember(active)
	ns.Debug.Log("guide", "skipped " .. tostring(skipped[id]))
	ns.Print("Skipped " .. skipped[id] .. " for this trip. Undo skip brings it back.")
	G.Update()
end

function G.UndoSkips()
	if not next(skipped) then
		return
	end
	skipped = {}
	remember(active)
	ns.Debug.Log("guide", "skips undone")
	G.Update()
end

-- the next stop is the dungeon's door: you're done preparing
function G.NextIsEntrance()
	local first = plan and routeList()[1]
	return first ~= nil and first.arrive == true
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

-- what's left to do at a stop, as the game words it ("Altered Snapjaw Shell: 3/8"); nil for pickups and hand-ins
function G.StopCounts(stop)
	if not (stop and stop.questID) or stop.arrive then
		return nil
	end
	local goal = stop.goal
	if goal then
		for _, o in ipairs(J.Objectives(stop.questID) or {}) do
			if o.text:find(goal.name, 1, true) then
				return not o.done and { o.text } or nil
			end
		end
		return (goal.need and goal.need > 1 and not goal.done) and { goal.name .. ": " .. (goal.have or 0) .. "/" .. goal.need } or nil
	end
	if stop.kind ~= "objective" and stop.kind ~= "kill" then
		return nil
	end
	return J.OpenObjectives(stop.questID)
end

-- the journal's details for a stop's quest (the dungeon quest, the step after it, or a chain step)
function G.StopDetails(stop)
	local row = stop and stop.row
	if not (stop and stop.questID) then
		return nil
	end
	if row and row.quest and row.quest.id == stop.questID then
		return row.quest
	end
	if row and row.afterID == stop.questID and type(row.afterDetails) == "table" then
		return row.afterDetails
	end
	return J.StepDetails(stop.questID)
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
		if row.handIn then
			ns.Print("Nothing marks where " .. J.QuestName(row.questWaypoint) .. "'s objective is, so this points at where it's handed in.")
			if not ns.Waypoints.Set(row.handIn, handInTitle(row, rowTitle(row))) then
				ns.Waypoints.OpenMap(row.handIn)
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
