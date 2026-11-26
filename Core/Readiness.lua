local ns = WorthPreparing
local J = ns.Journal

-- Row states:
--   done        handed in
--   dungeondone the part done inside is behind you (chains that end outside)
--   have        in your log, or the chain step done inside is
--   inside      picked up inside, nothing to do first
--   missing     something to pick up or finish before going in
--   turnin      finished in your log, handed in outside: the run is behind you
--   low         your level is too low for the next step
-- "need" counts have + inside + missing; "ready" means missing == 0.

local R = {}
ns.Readiness = R

local ORDER = { missing = 1, turnin = 2, low = 3, have = 4, inside = 5, dungeondone = 6, done = 7 }
R.STATE_ORDER = ORDER

local function lastInsideStep(quest, chain, dungeonName)
	local found
	for i = 1, J.ChainPrereqEnd(quest, chain) do
		local step = chain[i]
		if type(step) == "table" and step.id and J.ObjectiveInside(J.StepDetails(step.id), dungeonName) then
			found = step
		end
	end
	return found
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

local function evaluateQuest(quest, dungeonName, level)
	local row = { quest = quest, name = quest.name, level = quest.level, requires = quest.requires }

	if J.TurnedIn(quest.id) then
		row.state, row.text = "done", "Done"
		return row
	end
	if J.InLog(quest.id) then
		if not turnInRow(row, quest.id, quest, dungeonName) then
			row.state = "have"
			row.text = J.Finished(quest.id) and "In your log, ready to turn in" or "In your log"
		end
		return row
	end

	local chain = J.ChainOf(quest.id)
	local hasChain = type(chain) == "table" and #chain > 0
	local outsideQuest = quest.dungeonStep == false

	if hasChain and outsideQuest then
		local inside = lastInsideStep(quest, chain, dungeonName)
		if inside and J.TurnedIn(inside.id) then
			row.state, row.text = "dungeondone", "Dungeon part done"
			return row
		end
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
			if J.ObjectiveInside(details, dungeonName) then
				if not turnInRow(row, step.id, details, dungeonName, stepName(step)) then
					row.state, row.text = "have", "In your log: " .. stepName(step)
				end
			elseif J.Finished(step.id) then
				row.state = "missing"
				row.text = "Turn in " .. stepName(step) .. (details.turnin and (" to " .. details.turnin) or "")
				row.target = J.TurnInSpot(details, step.id)
			else
				row.state = "missing"
				row.text = "Finish " .. stepName(step) .. " first" .. (details.objective and (": " .. details.objective) or "")
				row.target = J.ObjectiveSpot(details)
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
	if type(chain) ~= "table" or #chain == 0 then
		return nil
	end
	local last = J.ChainPrereqEnd(quest, chain)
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
	local result = { dungeon = dungeon, rows = {}, need = 0, missing = 0, have = 0, inside = 0, done = 0, low = 0, turnin = 0,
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
				elseif s == "turnin" then
					result.turnin = result.turnin + 1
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
	elseif result.need > 0 then
		result.verdict = "ready"
	elseif result.turnin > 0 then
		result.verdict = "turnin"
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
	if v == "missing" then
		local n = result.missing
		return n .. " missing", "Not ready: " .. n .. (n == 1 and " quest" or " quests") .. " to get first", C.missing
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
	elseif v == "low" then
		return "Too low", "Its quests open at a higher level", C.locked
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

-- the dungeons at your level with something to do (missing, ready, turn-ins), in level order
function R.AtYourLevel()
	local level, list = ns.PlayerLevel(), {}
	for _, dungeon in ipairs(J.Dungeons()) do
		if R.NearLevel(dungeon, level) then
			local result = R.Evaluate(dungeon)
			local v = result.verdict
			if v == "missing" or v == "ready" or v == "turnin" then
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
		if R.NearLevel(dungeon, level) then
			local result = R.Evaluate(dungeon)
			if result.verdict == "missing" or result.verdict == "ready" or result.verdict == "turnin" then
				return dungeon
			end
			best = best or dungeon
		end
	end
	return best or J.Dungeons()[1]
end
