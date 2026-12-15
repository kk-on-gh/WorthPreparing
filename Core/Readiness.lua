local ns = WorthPreparing
local J = ns.Journal

-- Row states:
--   done        handed in
--   dungeondone the part done inside is behind you (chains that end outside)
--   after       ...and the chain carries on outside: the next step and where (not counted in the verdict)
--   have        in your log, or the chain step done inside is
--   inside      picked up inside, nothing to do first
--   missing     something to pick up or finish before going in
--   turnin      finished in your log, handed in outside: the run is behind you
--   low         your level is too low for the next step
-- "need" counts have + inside + missing; "ready" means nothing missing and nothing too low.
-- Holding everything else with one too low is verdict "low" with need > 0: "1 too low".

local R = {}
ns.Readiness = R

local ORDER = { missing = 1, turnin = 2, low = 3, have = 4, inside = 5, after = 6, dungeondone = 7, done = 8 }
R.STATE_ORDER = ORDER

-- the chain's last step done or started inside (an item that drops there counts)
local function lastInsideStep(quest, chain, dungeonName)
	local found, at
	for i = 1, J.ChainPrereqEnd(quest, chain) do
		local step = chain[i]
		if type(step) == "table" and step.id then
			local details = J.StepDetails(step.id)
			if J.ObjectiveInside(details, dungeonName) or J.PickupInside(details, dungeonName) then
				found, at = step, i
			end
		end
	end
	return found, at
end

-- that step is behind you: handed in, or in your log with nothing of it left inside
local function insideStepDone(step, dungeonName)
	if J.TurnedIn(step.id) then
		return true
	end
	if not J.InLog(step.id) then
		return false
	end
	return J.Finished(step.id) or not J.ObjectiveInside(J.StepDetails(step.id), dungeonName)
end

local function stepName(step)
	local details = J.StepDetails(step.id)
	return step.name or details.name or ("Quest " .. tostring(step.id))
end

-- a quest started by an item: its name and "(drops from ...)", else nil
local function startItem(details)
	local item = details.startItem
	if type(item) ~= "table" or type(item[2]) ~= "string" then
		return nil
	end
	local source = type(item[4]) == "string" and item[4]:gsub("^%u", string.lower):gsub("%.$", ""):gsub("^(%a+ %a+):", "%1") or nil
	return item[2], source and (" (" .. source .. ")") or ""
end

-- a quest's start item already in the bags: its name (nil when not, or not known)
local function carriedStartItem(details)
	local item = details.startItem
	local id = type(item) == "table" and tonumber(item[1])
	if not id or type(item[2]) ~= "string" then
		return nil
	end
	return (J.ItemCount(id) or 0) > 0 and item[2] or nil
end

local function article(word)
	return word:match("^[AEIOUaeiou]") and "an " or "a "
end

-- an item that drops around the dungeon's entrance: the entrance is where to go for it
local function entranceFarm(details, dungeonName, item)
	local source = type(details.startItem) == "table" and type(details.startItem[4]) == "string" and details.startItem[4]:lower() or ""
	if not (source:find("entrance", 1, true) or source:find("outside the", 1, true)) then
		return nil
	end
	local dungeon = J.Find(dungeonName)
	local door = dungeon and J.EntranceSpot(dungeon)
	if door then
		door.kind = "objective"
		door.label = "Farm " .. article(item) .. item .. " at the entrance"
	end
	return door
end

-- finished and handed in outside: nothing left to do in the dungeon
local function turnInRow(row, id, details, dungeonName, name)
	if not J.Finished(id) or J.TurnInInside(details, dungeonName) then
		return false
	end
	row.state = "turnin"
	row.text = "Turn in " .. (name and (name .. " ") or "") .. (details.turnin and ("to " .. details.turnin) or "")
	row.target = J.TurnInSpot(details, id)
	return true
end

-- an after-the-run row for one quest: pick it up, work on it or hand it in, and where
local function pointAfter(row, quest, id, details, name)
	row.state = "after"
	local verb = J.InLog(id) and J.Finished(id) and "turn in " or (not J.InLog(id) and "pick up " or "")
	if name == quest.name then
		row.afterTitle = verb == "" and name or (verb:gsub("^%l", string.upper) .. name)
	else
		row.afterTitle = quest.name .. ": " .. verb .. name
	end
	row.afterKind = J.InLog(id) and (J.Finished(id) and "turnin" or "objective") or "pickup"
	if J.InLog(id) and J.Finished(id) then
		row.text = "After the run: turn in " .. name .. (details.turnin and (" to " .. details.turnin) or "")
		row.target = J.TurnInSpot(details, id)
	elseif J.InLog(id) then
		local open = J.OpenObjectives(id)
		if open then
			row.text = "After the run: " .. name .. ": " .. table.concat(open, ", ")
				.. (details.turnin and (", then turn in to " .. details.turnin) or "")
		else
			row.text = "After the run: " .. name .. (details.objective and (": " .. details.objective) or "")
		end
		row.target = J.ObjectiveSpot(details)
		row.questWaypoint, row.poiMaps = id, {}
		-- last resort when nothing marks the objective ("bring these to Nogg"): where it's handed in
		row.handIn, row.handInTo = J.TurnInSpot(details, id), details.turnin
		-- maps worth asking the game about: where it's handed in and where it started
		for _, spot in ipairs({ J.TurnInSpot(details, id) or false, J.StartSpot(id, details) or false }) do
			if spot and spot.mapID then
				row.poiMaps[#row.poiMaps + 1] = spot.mapID
			end
		end
	else
		row.text = "After the run: pick up " .. name .. (details.pickup and (" from " .. details.pickup) or "")
		row.target = J.StartSpot(id, details)
	end
	row.afterID, row.afterDetails = id, details
	return row
end

-- the dungeon part is behind you and the chain goes on outside: the next step, and where
local function afterRow(row, quest, chain, insideAt)
	-- from the inside step itself: it may still need handing in
	local last, i, nextStep = J.ChainPrereqEnd(quest, chain), insideAt, nil
	while i <= last do
		local stop = math.min(J.ChoiceEnd(chain, i), last)
		local done = false
		for k = i, stop do
			local s = chain[k]
			if type(s) == "table" and s.id and J.TurnedIn(s.id) then
				done = true
			end
		end
		if not done then
			nextStep = chain[i]
			break
		end
		i = stop + 1
	end
	if type(nextStep) == "table" and nextStep.id then
		return pointAfter(row, quest, nextStep.id, J.StepDetails(nextStep.id), stepName(nextStep))
	end
	return pointAfter(row, quest, quest.id, quest, quest.name)
end

-- a quest spread over several dungeons whose part here is done: says so, and where the rest is
local function partDoneRow(row, quest, dungeonName, logID, details)
	local done, left = J.PartDoneHere(quest, dungeonName, logID, details)
	if not done then
		return false
	end
	local base = dungeonName:match("^(.-):")
	local names = {}
	for i, name in ipairs(left) do
		local wing = base and name:match("^(.-):") == base and name:match(":%s*(.+)$")
		names[i] = wing and ("the " .. wing) or name:gsub("^The ", "the ")
	end
	row.state = "dungeondone"
	row.text = "Done here: " .. table.concat(done, ", ") .. (names[1] and (". The rest is in " .. table.concat(names, " and ")) or "")
	return true
end

local function evaluateQuest(quest, dungeonName, level)
	local row = { quest = quest, name = quest.name, level = quest.level, requires = quest.requires,
		attunement = quest.attuneFrom ~= nil or nil }

	if J.TurnedIn(quest.id) then
		for _, follow in ipairs(J.FollowUps(quest)) do
			if not J.TurnedIn(follow.id) then
				return pointAfter(row, quest, follow.id, follow.details, follow.name)
			end
		end
		row.state, row.text = "done", "Done"
		return row
	end
	local chain = J.ChainOf(quest.id)
	local hasChain = type(chain) == "table" and #chain > 0
	local outsideQuest = quest.dungeonStep == false
	local inside, insideAt
	if hasChain and outsideQuest then
		inside, insideAt = lastInsideStep(quest, chain, dungeonName)
	end
	local pastDungeon = inside ~= nil and insideStepDone(inside, dungeonName)

	-- an attunement counts once it's handed in, not while it's in the log
	if quest.attuneFrom and J.InLog(quest.id) then
		row.state = "missing"
		if J.Finished(quest.id) then
			row.text = "Turn it in" .. (quest.turnin and (" to " .. quest.turnin) or "") .. " to be let in"
			row.target = J.TurnInSpot(quest, quest.id)
		else
			row.text = "In your log. Finish it in " .. quest.attuneFrom .. (quest.objective and (": " .. quest.objective) or "")
			local from = J.Find(quest.attuneFrom)
			row.target = J.ObjectiveSpot(quest) or (from and J.EntranceSpot(from))
		end
		return row
	end
	if J.InLog(quest.id) then
		if turnInRow(row, quest.id, quest, dungeonName) then
			return row
		end
		if pastDungeon then
			return afterRow(row, quest, chain, insideAt)
		end
		if partDoneRow(row, quest, dungeonName, quest.id, quest) then
			return row
		end
		-- picked up inside, and what's left of it is out in the world: the run is behind you
		if not J.Character() and not J.Finished(quest.id) and J.PickupInside(quest, dungeonName) then
			local outside, where = J.WorkOutside(quest.id, dungeonName)
			if outside then
				pointAfter(row, quest, quest.id, quest, quest.name)
				row.target = row.target or where
				return row
			end
		end
		-- picked up, but the things to grab next to it aren't in the bags yet
		if not J.Finished(quest.id) then
			local items, unknown = J.MissingRouteItems(quest)
			if items[1] then
				local names = {}
				for i, item in ipairs(items) do
					names[i] = item.name .. ((item.count > 1 and not unknown) and (" (" .. J.ItemCount(item.itemID) .. "/" .. item.count .. ")") or "")
				end
				local list = #names > 1 and (table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]) or names[1]
				if unknown then
					-- can't see their bags: say what to check, without calling it missing
					local character = J.Character()
					row.state, row.unsureItems = "have", items
					row.text = "In the log. Needs the " .. list .. " in the bags: "
						.. (character and character.party and "their Worth Preparing is too old to say if they have them"
							or "log onto them once so Worth Preparing can check")
					return row
				end
				row.state, row.routeItems = "missing", items
				row.text = "Pick up the " .. list .. (items[1].place and (" in " .. items[1].place) or "") .. " before going in"
				row.target = items[1].spot
				return row
			end
		end
		row.state = "have"
		row.text = J.Finished(quest.id) and "In your log, ready to turn in" or "In your log"
		return row
	end

	if pastDungeon then
		return afterRow(row, quest, chain, insideAt)
	end

	local step = hasChain and J.NextChainStep(quest) or nil
	if step and step.id then
		local details = J.StepDetails(step.id)
		row.step = step
		row.chainTotal = J.ChainPrereqEnd(quest, chain)
		for i, s in ipairs(chain) do
			if s == step then
				row.chainIndex = i
			end
		end
		if J.InLog(step.id) then
			-- what handing this one in opens: the next step, or the dungeon quest itself
			local nextAt = J.ChoiceEnd(chain, row.chainIndex or 1) + 1
			local after = nextAt <= row.chainTotal and chain[nextAt] or nil
			if type(after) == "table" and after.id then
				local d = J.StepDetails(after.id)
				row.thenText = "Then: " .. stepName(after) .. (d.pickup and (", from " .. d.pickup) or "")
			else
				row.thenText = "Then: " .. quest.name .. (quest.pickup and (", from " .. quest.pickup) or "")
			end
			if J.ObjectiveInside(details, dungeonName) then
				if partDoneRow(row, quest, dungeonName, step.id, details) then
					return row
				end
				if not turnInRow(row, step.id, details, dungeonName, stepName(step)) then
					row.state, row.text = "have", "In your log: " .. stepName(step)
				end
			elseif J.Finished(step.id) then
				row.state, row.stepInLog, row.stepFinished = "missing", true, true
				row.text = "Turn in " .. stepName(step) .. (details.turnin and (" to " .. details.turnin) or "")
				row.target = J.TurnInSpot(details, step.id)
			else
				row.state, row.stepInLog = "missing", true
				row.text = "Finish " .. stepName(step) .. " first" .. (details.objective and (": " .. details.objective) or "")
				row.target = J.ObjectiveSpot(details)
				-- no spot in the journal ("find a way into Dalaran"): the game's own marker, asked on its likely maps
				if not row.target then
					row.questWaypoint, row.poiMaps = step.id, {}
					row.handIn, row.handInTo = J.TurnInSpot(details, step.id), details.turnin
					local dungeon = J.Find(dungeonName)
					for _, spot in ipairs({ J.TurnInSpot(details, step.id) or false, J.StartSpot(step.id, details) or false,
						dungeon and J.EntranceSpot(dungeon) or false }) do
						if spot and spot.mapID then
							row.poiMaps[#row.poiMaps + 1] = spot.mapID
						end
					end
				end
			end
			-- where to find it in your quest log, when the game files it under another zone
			if not J.Character() and (row.state == "missing" or row.state == "have") then
				local header = J.LogHeader(step.id)
				if header and header ~= dungeonName then
					row.text = row.text .. " (in your quest log under " .. header .. ")"
				end
			end
			return row
		end
		local need = tonumber(details.requires)
		if need and level < need then
			row.state, row.text, row.requires = "low", "Chain opens at level " .. need, need
			return row
		end
		if J.PickupInside(details, dungeonName) then
			row.state, row.text = "inside", "Next part starts inside: " .. stepName(step)
			return row
		end
		row.state = "missing"
		local verb = (row.chainIndex or 1) > 1 and "Next in the chain: " or "Start the chain: "
		local item, source = startItem(details)
		local name = stepName(step)
		if item and (item == name or name == quest.name) then
			row.text = verb .. "loot " .. article(item) .. item .. source
		elseif item then
			row.text = verb .. name .. ", from " .. article(item) .. item .. source
		else
			row.text = verb .. name .. (details.pickup and (", from " .. details.pickup) or "")
		end
		row.target = J.StartSpot(step.id, details) or (item and entranceFarm(details, dungeonName, item))
		return row
	end

	if outsideQuest and hasChain then
		row.state, row.text = "dungeondone", "Dungeon part done"
		return row
	end

	local need = tonumber(quest.requires)
	if need and level < need then
		row.state, row.text = "low", "From level " .. need
		return row
	end
	if J.PickupInside(quest, dungeonName) then
		local carried = carriedStartItem(quest)
		local bags = J.Character() and "their bags" or "your bags"
		if carried and J.ObjectiveInside(quest, dungeonName) then
			row.state, row.text = "have", "Open the " .. carried .. " in " .. bags .. " to start it"
			return row
		elseif carried then
			row.state, row.afterID, row.afterDetails, row.afterKind = "after", quest.id, quest, "pickup"
			row.afterTitle = "Open the " .. carried .. " in " .. bags
			row.text = "After the run: open the " .. carried .. " in " .. bags .. " to start it"
			return row
		end
		local item, source = startItem(quest)
		row.state = "inside"
		row.text = item and ("From " .. article(item) .. item .. source) or (quest.pickup and ("From " .. quest.pickup)) or "Picked up inside"
		return row
	end
	row.state = "missing"
	local item, source = startItem(quest)
	row.text = item and ("Starts from " .. article(item) .. item .. source) or ("Get it from " .. (quest.pickup or "its quest giver"))
	row.target = J.StartSpot(quest.id, quest) or (item and entranceFarm(quest, dungeonName, item))
	return row
end

-- a quest's chain, each step sorted by when it happens:
--   before (picked up and done before going in), dungeon (picked up outside, done inside),
--   inside (picked up inside), after (after the run)
-- { steps = { { id, name, where, state = "done" | "log" | "todo" } }, before, beforeDone, after }
local function stepState(id)
	if J.TurnedIn(id) then
		return "done"
	elseif J.InLog(id) then
		return "log"
	end
	return "todo"
end

local function chainInfo(quest, dungeonName)
	local chain = J.ChainOf(quest.id)
	local follows = J.FollowUps(quest)
	if type(chain) ~= "table" or #chain == 0 then
		if not follows[1] then
			return nil
		end
		chain = {}
	end
	local last = #chain > 0 and J.ChainPrereqEnd(quest, chain) or 0
	-- dungeonStep false on a chain: the dungeon part is a step, the rest comes after the run
	local insideAt
	if quest.dungeonStep == false then
		for k = 1, last do
			local step = chain[k]
			if type(step) == "table" and step.id and J.ObjectiveInside(J.StepDetails(step.id), dungeonName) then
				insideAt = k
			end
		end
	end
	local afterRun = insideAt ~= nil
	-- "before" counts the steps up to your first trip inside: a chain may go in and out more than once
	local info = { steps = {}, before = 0, beforeDone = 0, after = false }
	local leading = true
	local function add(id, name, where, item)
		local state = stepState(id)
		info.steps[#info.steps + 1] = { id = id, name = name, where = where, state = state, item = item }
		if leading and (where == "before" or where == "dungeon") then
			info.before = info.before + 1
			if state == "done" or (where == "dungeon" and state == "log") then
				info.beforeDone = info.beforeDone + 1
			end
		end
		if where ~= "before" then
			leading = false
		end
		if where == "after" then
			info.after = true
		end
	end
	local i = 1
	while i <= last do
		local step = chain[i]
		if type(step) == "table" and step.id then
			local details = J.StepDetails(step.id)
			local where
			if insideAt and i > insideAt then
				where = "after"
			elseif J.PickupInside(details, dungeonName) then
				where = "inside"
			elseif i == insideAt or J.ObjectiveInside(details, dungeonName) then
				where = "dungeon"
			else
				where = "before"
			end
			add(step.id, step.name or details.name or ("Quest " .. step.id), where,
				type(details.startItem) == "table" and details.startItem[2] or nil)
		end
		i = J.ChoiceEnd(chain, i) + 1
	end
	if afterRun then
		add(quest.id, quest.name, "after")
	else
		add(quest.id, quest.name, J.PickupInside(quest, dungeonName) and "inside" or "dungeon")
	end
	for _, follow in ipairs(follows) do
		add(follow.id, follow.name, "after")
	end
	return info
end
R.ChainInfo = chainInfo

local cache, cacheGen, gen = {}, -1, 0

function R.Invalidate()
	gen = gen + 1
end

local evaluate

-- a dungeon's verdict and the rows behind it, right now: for the character logged in, or for a
-- saved one (a Core/Characters.lua snapshot); the logged-in one is always read live
function R.Evaluate(dungeon, character)
	if character and ns.Characters.IsCurrent(character.key) then
		character = nil
	end
	if cacheGen ~= gen then
		cache, cacheGen = {}, gen
	end
	local key = dungeon.name .. "|" .. (character and character.key or "")
	local hit = cache[key]
	if not hit then
		J.SetCharacter(character)
		local ok, result = pcall(evaluate, dungeon, character)
		J.SetCharacter(nil)
		if not ok then
			error(result, 0)
		end
		hit = result
		cache[key] = hit
	end
	return hit
end

function evaluate(dungeon, character)
	local level = character and character.level or ns.PlayerLevel()
	local result = { dungeon = dungeon, rows = {}, need = 0, missing = 0, have = 0, inside = 0, done = 0, low = 0, turnin = 0, after = 0,
		unavailable = {} }
	local countClass = ns.GetSettings().countClassQuests
	for _, quest in ipairs(dungeon.page.quests or {}) do
		local listed = type(quest) == "table" and quest.id and not quest.hideFromMainList and not J.IsRepeatable(quest)
		local counts = listed and J.CountsForPlayer(quest)
		-- not for this character: kept apart, with the reason, for "Not for this character"
		if listed and not (counts and not (quest.classOnly and not countClass)) then
			result.unavailable[#result.unavailable + 1] = { quest = quest,
				reason = counts and "Class quests are turned off (Options)" or J.WhyNot(quest) }
		end
		if listed and counts and not (quest.classOnly and not countClass) then
			local ok, row = pcall(evaluateQuest, quest, dungeon.name, level)
			if ok and row then
				row.text = ns.Clean(row.text)
				if row.state ~= "done" then
					local okChain, chain = pcall(chainInfo, quest, dungeon.name)
					row.chain = okChain and chain or nil
				end
				result.rows[#result.rows + 1] = row
				local s = row.state
				if s == "missing" then
					result.missing = result.missing + 1
				elseif s == "have" then
					result.have = result.have + 1
				elseif s == "inside" then
					result.inside = result.inside + 1
				elseif s == "low" then
					result.low = result.low + 1
					local at = tonumber(row.requires)
					if at and (not result.lowFrom or at < result.lowFrom) then
						result.lowFrom = at
					end
				elseif s == "turnin" then
					result.turnin = result.turnin + 1
				elseif s == "after" then
					result.after = result.after + 1
				else
					result.done = result.done + 1
				end
			end
		end
	end
	result.need = result.missing + result.have + result.inside
	table.sort(result.rows, function(a, b)
		if ORDER[a.state] ~= ORDER[b.state] then
			return ORDER[a.state] < ORDER[b.state]
		end
		return (a.name or "") < (b.name or "")
	end)

	if #result.rows == 0 then
		result.verdict = "none"
	elseif result.missing > 0 then
		result.verdict = "missing"
	elseif result.need > 0 and result.low == 0 then
		result.verdict = "ready"
	elseif result.need > 0 then
		result.verdict = "low"
	elseif result.turnin > 0 then
		result.verdict = "turnin"
	elseif result.after > 0 then
		result.verdict = "after"
	elseif result.low > 0 then
		result.verdict = "low"
	else
		result.verdict = "done"
	end
	return result
end

-- short and long verdict text, and its color
function R.Describe(result)
	local v = result.verdict
	local C = ns.COLORS
	local low = result.low or 0
	local later = low > 0 and (low .. (low == 1 and " quest opens" or " quests open")
		.. (result.lowFrom and ((low == 1 and " at level " or " from level ") .. result.lowFrom) or " at a higher level")) or nil
	if v == "missing" then
		local n = result.missing
		return n .. " missing", "Not ready: " .. n .. (n == 1 and " quest" or " quests") .. " to get first"
			.. (later and (", and " .. later) or ""), C.missing
	elseif v == "ready" then
		local have, inside = result.have, result.inside
		local long
		if have > 0 and inside > 0 then
			long = "Ready to go in: " .. have .. " in your log, " .. inside .. " picked up inside"
		elseif have > 0 then
			long = "Ready to go in: you have all " .. have .. (have == 1 and " quest" or " quests")
		else
			long = "Ready to go in: " .. (inside == 1 and "its quest is" or "its quests are all") .. " picked up inside"
		end
		return "Ready", long, C.ready
	elseif v == "turnin" then
		local n = result.turnin
		return "Turn in " .. n, "Run done: " .. n .. (n == 1 and " quest" or " quests") .. " to turn in", C.inside
	elseif v == "low" and (result.need or 0) > 0 then
		return low .. " too low", "Not ready: " .. later .. ". You have the rest.", C.locked
	elseif v == "low" then
		return "Too low", "Its quests open at a higher level" .. (result.lowFrom and (", from level " .. result.lowFrom) or ""), C.locked
	elseif v == "after" then
		local n = result.after
		return "Continued", "Nothing left inside. " .. n .. (n == 1 and " chain carries" or " chains carry") .. " on outside, see After the run", C.inside
	elseif v == "done" then
		return "Done", "Every quest here is done", C.done
	end
	return "No quests", "No quests here for your character", C.locked
end

-- dungeons whose range is near the player's level
function R.NearLevel(dungeon, level)
	level = level or ns.PlayerLevel()
	return level >= dungeon.min - 3 and level <= dungeon.max + 2
end

-- worth listing at your level: something to get, ready, turn-ins, or holding quests with one too low
function R.Worth(result)
	local v = result.verdict
	return v == "missing" or v == "ready" or v == "turnin" or v == "after" or (v == "low" and (result.need or 0) > 0)
end

-- the dungeons at your level with something to do (missing, ready, turn-ins), in level order
function R.AtYourLevel()
	local level, list = ns.PlayerLevel(), {}
	for _, dungeon in ipairs(J.Dungeons()) do
		if R.NearLevel(dungeon, level) and not ns.IsDungeonHidden(dungeon.name) then
			local result = R.Evaluate(dungeon)
			if R.Worth(result) then
				list[#list + 1] = { dungeon = dungeon, result = result }
			end
		end
	end
	return list
end

function R.SuggestedDungeon()
	local inside = J.DungeonsForInstance()
	if inside[1] then
		return inside[1]
	end
	local level = ns.PlayerLevel()
	local best
	for _, dungeon in ipairs(J.Dungeons()) do
		if R.NearLevel(dungeon, level) and not ns.IsDungeonHidden(dungeon.name) then
			local result = R.Evaluate(dungeon)
			if R.Worth(result) then
				return dungeon
			end
			best = best or dungeon
		end
	end
	return best or J.Dungeons()[1]
end
