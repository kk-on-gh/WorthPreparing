local ns = WorthPreparing

-- Read-only bridge to ForeverDungeonJournal. FDJ's namespace isn't a public API, so every
-- call is guarded and has a plain fallback.
local J = {}
ns.Journal = J

local function fdj()
	local t = _G.ForeverDungeonJournal_NS
	return type(t) == "table" and type(t.DB) == "table" and t or nil
end

function J.Available()
	return fdj() ~= nil
end

function J.Version()
	local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	return get and get("ForeverDungeonJournal", "Version") or nil
end

-- FDJ.<name>(...), or nil when it's missing or errors
local function call(name, ...)
	local t = fdj()
	local fn = t and t[name]
	if type(fn) ~= "function" then
		return nil, false
	end
	local ok, a, b = pcall(fn, ...)
	if not ok then
		return nil, false
	end
	return a, true, b
end

local function table_(name)
	local t = fdj()
	return t and type(t[name]) == "table" and t[name] or {}
end

local function parseRange(text)
	local lo, hi = tostring(text or ""):match("(%d+)%s*%-%s*(%d+)")
	lo, hi = tonumber(lo), tonumber(hi)
	if not lo then
		lo = tonumber(tostring(text or ""):match("(%d+)"))
		hi = lo
	end
	return lo, hi
end

local cache

-- raids' sizes by page name, in FDJ's order
local function raidSizes()
	local sizes, order = {}, {}
	for i, raid in ipairs(table_("RAIDS")) do
		if type(raid) == "table" and type(raid.page) == "string" then
			sizes[raid.page] = tonumber(raid.size)
			order[raid.page] = i
		end
	end
	return sizes, order
end

-- every real dungeon page in FDJ's own order, then the raids
function J.Dungeons()
	local t = fdj()
	if not t then
		return {}
	end
	if cache then
		return cache
	end
	local list, seen = {}, {}
	local sizes, raidOrder = raidSizes()
	local function add(name)
		local page = t.DB[name]
		if seen[name] or type(page) ~= "table" or page.questChainPage or type(page.quests) ~= "table" then
			return
		end
		seen[name] = true
		local lo, hi = parseRange(page.level)
		list[#list + 1] = {
			name = name,
			raid = page.raidPage == true or nil,
			size = page.raidPage and sizes[name] or nil,
			min = lo or 0,
			max = hi or lo or 0,
			levelText = page.level,
			location = page.location,
			description = page.description,
			icon = page.icon,
			page = page,
		}
	end
	for _, name in ipairs(table_("ORDER")) do
		add(name)
	end
	local extra = {}
	for name, page in pairs(t.DB) do
		if not seen[name] then
			extra[#extra + 1] = { name = name, raid = type(page) == "table" and page.raidPage == true }
		end
	end
	table.sort(extra, function(a, b)
		if a.raid ~= b.raid then
			return b.raid
		end
		local ra, rb = raidOrder[a.name] or math.huge, raidOrder[b.name] or math.huge
		if ra ~= rb then
			return ra < rb
		end
		return a.name < b.name
	end)
	for _, e in ipairs(extra) do
		add(e.name)
	end
	-- a raid's attunement: quests on other pages FDJ tags with its key (Onyxia's Drakefire Amulet, in UBRS)
	for _, dungeon in ipairs(list) do
		local key = dungeon.raid and dungeon.page.raidKey
		if key then
			local quests, ids = {}, {}
			for _, quest in ipairs(dungeon.page.quests) do
				quests[#quests + 1] = quest
				ids[quest.id or false] = true
			end
			for _, other in ipairs(list) do
				for _, quest in ipairs(other.raid and {} or other.page.quests) do
					if type(quest) == "table" and quest.attunement == key and quest.id and not ids[quest.id] then
						local copy = {}
						for k, v in pairs(quest) do
							copy[k] = v
						end
						copy.attuneFrom = other.name
						quests[#quests + 1] = copy
						ids[quest.id] = true
					end
				end
			end
			if #quests > #dungeon.page.quests then
				dungeon.page = setmetatable({ quests = quests }, { __index = dungeon.page })
			end
		end
	end
	cache = list
	return list
end

-- "40-player raid", or nil for a dungeon
function J.SizeText(dungeon)
	if not (dungeon and dungeon.raid) then
		return nil
	end
	return dungeon.size and (dungeon.size .. "-player raid") or "Raid"
end

function J.Find(name)
	for _, dungeon in ipairs(J.Dungeons()) do
		if dungeon.name == name then
			return dungeon
		end
	end
end

function J.StepDetails(id)
	return table_("QUEST_PREREQ_DETAILS")[id] or {}
end

function J.ChainOf(id)
	local chain, found = call("PrereqChainOf", id)
	if found then
		return chain
	end
	return table_("QUEST_PREREQ_CHAINS")[id]
end

-- where the game's own map marks a quest in your log, tried on the given maps and the one you're on
function J.QuestPOI(questID, mapIDs)
	if not (C_QuestLog and C_QuestLog.GetQuestsOnMap) then
		return nil
	end
	local tries = {}
	for _, m in ipairs(mapIDs or {}) do
		tries[#tries + 1] = m
	end
	if C_Map and C_Map.GetBestMapForUnit then
		local ok, here = pcall(C_Map.GetBestMapForUnit, "player")
		if ok and here then
			tries[#tries + 1] = here
		end
	end
	for _, mapID in ipairs(tries) do
		local ok, list = pcall(C_QuestLog.GetQuestsOnMap, mapID)
		for _, entry in ipairs(ok and type(list) == "table" and list or {}) do
			if entry.questID == questID and entry.x and entry.y then
				return { mapID = mapID, x = entry.x, y = entry.y }
			end
		end
	end
	return nil
end

-- any dungeon quest or chain step's name, by id
local names
function J.QuestName(id)
	if not names then
		names = {}
		for _, dungeon in ipairs(J.Dungeons()) do
			for _, quest in ipairs(dungeon.page.quests or {}) do
				if type(quest) == "table" and quest.id then
					names[quest.id] = names[quest.id] or quest.name
					for _, step in ipairs(J.ChainOf(quest.id) or {}) do
						if type(step) == "table" and step.id then
							names[step.id] = names[step.id] or step.name or J.StepDetails(step.id).name
						end
					end
					for followID, name in pairs(J.FollowIDs(quest)) do
						names[followID] = names[followID] or name
					end
				end
			end
		end
	end
	return names[id] or J.StepDetails(id).name or ("Quest " .. tostring(id))
end

function J.ChainPrereqEnd(quest, chain)
	local last, found = call("ChainPrereqEnd", quest, chain)
	if found and type(last) == "number" then
		return last
	end
	for i, step in ipairs(chain) do
		if type(step) == "table" and step.id == quest.id then
			return i - 1
		end
	end
	return #chain
end

local function logIndex(id)
	if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
		local ok, index = pcall(C_QuestLog.GetLogIndexForQuestID, id)
		return ok and type(index) == "number" and index > 0
	end
	return false
end

-- a saved character to answer for instead of the one logged in (Core/Characters.lua snapshot)
local ctx

function J.SetCharacter(snapshot)
	ctx = snapshot
end

function J.Character()
	return ctx
end

function J.TurnedIn(id)
	if ctx then
		return ctx.completed[id] == true
	end
	local done, found = call("QuestTurnedIn", id)
	if found then
		return done == true
	end
	if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
		local ok, value = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
		return ok and value == true
	end
	return false
end

function J.InLog(id)
	if ctx then
		return ctx.log[id] ~= nil
	end
	local inLog, found = call("IsQuestInLog", id)
	if found then
		return inLog == true
	end
	return logIndex(id)
end

-- in your log with nothing to tick off ("take the shard to Ratchet"): the game never calls these complete
local function nothingToDo(id)
	if not (C_QuestLog and C_QuestLog.GetQuestObjectives) or not logIndex(id) then
		return false
	end
	local ok, list = pcall(C_QuestLog.GetQuestObjectives, id)
	return ok and type(list) == "table" and #list == 0
end

function J.Finished(id)
	if ctx then
		return ctx.log[id] == true
	end
	local done, found = call("IsQuestFinished", id)
	if found and done == true then
		return true
	end
	if not found and C_QuestLog and C_QuestLog.IsComplete and logIndex(id) then
		local ok, value = pcall(C_QuestLog.IsComplete, id)
		if ok and value == true then
			return true
		end
	end
	return nothingToDo(id)
end

-- a chain step that's one of several alternatives: the last of them (else i itself)
function J.ChoiceEnd(chain, i)
	local _, found, last = call("ChainInChoice", chain, i)
	if found and type(last) == "number" and last > i then
		return last
	end
	return i
end

function J.NextChainStep(quest)
	if not ctx then
		local step, found = call("NextChainStep", quest)
		if found then
			return step
		end
	end
	local chain = J.ChainOf(quest.id)
	if type(chain) ~= "table" then
		return nil
	end
	local last, i = J.ChainPrereqEnd(quest, chain), 1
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
			return chain[i]
		end
		i = stop + 1
	end
	return nil
end

local function classMatches(classOnly, token)
	if not classOnly then
		return true
	end
	if type(token) ~= "string" then
		return false
	end
	if type(classOnly) == "table" then
		for _, c in ipairs(classOnly) do
			if tostring(c):upper() == token:upper() then
				return true
			end
		end
		return false
	end
	return tostring(classOnly):upper() == token:upper()
end

-- class, profession, faction, race and "not in the game" checks
function J.CountsForPlayer(quest)
	local faction = ctx and ctx.faction
	if not faction then
		local ok, mine = pcall(UnitFactionGroup, "player")
		faction = ok and mine or nil
	end
	if (quest.faction == "Alliance" or quest.faction == "Horde") and type(faction) == "string" and faction ~= ""
		and faction ~= quest.faction then
		return false
	end
	if ctx then
		-- professions aren't in the snapshot: their quests show only for the character logged in
		if not classMatches(quest.classOnly, ctx.class) or quest.profession or quest.unavailable then
			return false
		end
		if type(quest.unavailableRaces) == "table" and ctx.race and quest.unavailableRaces[ctx.race] then
			return false
		end
		for _, other in ipairs(type(quest.lostIf) == "table" and quest.lostIf or {}) do
			if ctx.completed[other] and not ctx.completed[quest.id] and ctx.log[quest.id] == nil then
				return false
			end
		end
		return true
	end
	local counts, found = call("QuestCountsForCharacter", quest)
	if found and not counts then
		return false
	end
	if not found and quest.classOnly then
		local _, token = UnitClass("player")
		if not classMatches(quest.classOnly, token) then
			return false
		end
	end
	if call("IsQuestUnavailable", quest) or call("IsQuestLost", quest) then
		return false
	end
	return true
end

-- every quest the dungeons need, chains included: what a character snapshot keeps
local allIDs

function J.AllQuestIDs()
	if allIDs then
		return allIDs
	end
	local ids, seen = {}, {}
	local function add(id)
		if type(id) == "number" and id > 0 and not seen[id] then
			seen[id] = true
			ids[#ids + 1] = id
		end
	end
	for _, dungeon in ipairs(J.Dungeons()) do
		for _, quest in ipairs(dungeon.page.quests or {}) do
			if type(quest) == "table" and quest.id then
				add(quest.id)
				for _, step in ipairs(J.ChainOf(quest.id) or {}) do
					if type(step) == "table" then
						add(step.id)
					end
				end
				for _, other in ipairs(type(quest.lostIf) == "table" and quest.lostIf or {}) do
					add(other)
				end
				for id in pairs(J.FollowIDs(quest)) do
					add(id)
				end
			end
		end
	end
	if #ids > 0 then
		allIDs = ids
	end
	return ids
end

local function titleCase(word)
	word = tostring(word or ""):lower()
	return word:sub(1, 1):upper() .. word:sub(2)
end

-- why a quest isn't for this character (the one logged in, or the saved one J answers for)
function J.WhyNot(quest)
	local faction = ctx and ctx.faction
	if not ctx then
		local ok, mine = pcall(UnitFactionGroup, "player")
		faction = ok and mine or nil
	end
	if (quest.faction == "Alliance" or quest.faction == "Horde") and faction and faction ~= quest.faction then
		return quest.faction .. " only"
	end
	local token = ctx and ctx.class or select(2, UnitClass("player"))
	if quest.classOnly and not classMatches(quest.classOnly, token) then
		local class = type(quest.classOnly) == "table" and quest.classOnly[1] or quest.classOnly
		local name = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[tostring(class):upper()] or titleCase(class)
		return name .. " quest"
	end
	if quest.unavailable and not J.TurnedIn(quest.id) then
		return "Not in the game right now"
	end
	local race, raceName = ctx and ctx.race, ctx and ctx.raceName
	if not ctx then
		local ok, name, file = pcall(UnitRace, "player")
		race, raceName = ok and file or nil, ok and name or nil
	end
	if type(quest.unavailableRaces) == "table" and race and quest.unavailableRaces[race] then
		return "Not available to " .. (raceName or race)
	end
	if quest.profession then
		local needs = "Needs " .. titleCase(quest.profession)
		if ctx then
			return needs .. " (only checked for the character you're playing)"
		end
		return needs
	end
	for _, other in ipairs(type(quest.lostIf) == "table" and quest.lostIf or {}) do
		if J.TurnedIn(other) then
			return "Locked out by a quest you did"
		end
	end
	return "Not for this character"
end

function J.IsRepeatable(quest)
	if quest.repeatable then
		return true
	end
	return call("IsRepeatableQuest", quest) == true
end

local function pickupInside(details, dungeonName)
	if details.startsInDungeon then
		return true
	end
	local inside, found = call("StartsInsideDungeon", details.pickup)
	if inside then
		return true
	end
	if not found and type(details.pickup) == "string" and details.pickup:lower():find("inside ", 1, true) then
		return true
	end
	local drops, foundDrops = call("StartItemDropsIn", details, dungeonName)
	if foundDrops then
		return drops == true
	end
	-- an item whose drop names the dungeon (not its entrance), or that one of its bosses drops
	local source = type(details.startItem) == "table" and type(details.startItem[4]) == "string" and details.startItem[4]:lower()
	if source and not (source:find("outside", 1, true) or source:find("near ", 1, true) or source:find("entrance", 1, true)) then
		local base = (dungeonName:match("^(.-):") or dungeonName):lower():gsub("^the ", "")
		if source:find(base, 1, true) then
			return true
		end
	end
	local item = type(details.startItem) == "table" and tonumber(details.startItem[1])
	local dungeon = item and J.Find(dungeonName)
	for _, boss in ipairs(dungeon and dungeon.page.bosses or {}) do
		for _, loot in ipairs(type(boss) == "table" and boss.loot or {}) do
			if type(loot) == "table" and tonumber(loot[1]) == item then
				return true
			end
		end
	end
	return false
end
J.PickupInside = pickupInside

function J.ObjectiveInside(details, dungeonName)
	if details.objectiveInDungeon ~= nil then
		return details.objectiveInDungeon == true
	end
	local inside, found = call("ObjectiveInsideDungeon", details, dungeonName)
	if found then
		return inside == true
	end
	local name = (dungeonName:match("^(.-):") or dungeonName):lower():gsub("^the ", "")
	local texts = { details.objective, details.turnin }
	for _, item in ipairs(type(details.requiredItems) == "table" and details.requiredItems or {}) do
		texts[#texts + 1] = type(item) == "table" and item[4] or nil
	end
	for _, text in pairs(texts) do
		text = type(text) == "string" and text:lower() or ""
		if text:find(name, 1, true) and (text:find("inside", 1, true) or text:find("within", 1, true)
			or not (text:find("outside", 1, true) or text:find("near ", 1, true) or text:find("entrance", 1, true))) then
			return true
		end
	end
	return false
end

local EM_DASH = "\226\128\148"

local function spot(t, kind)
	if type(t) == "table" and tonumber(t.mapID) and tonumber(t.x) and tonumber(t.y) then
		local label = type(t.label) == "string" and t.label:gsub("%s*" .. EM_DASH .. "%s*", ", ") or nil
		return { mapID = t.mapID, x = t.x, y = t.y, label = label, detail = t.detail, kind = kind }
	end
end

local npcIndex

local function npcKey(loc)
	if type(loc) ~= "table" or not loc.mapID then
		return nil
	end
	local raw = loc.targetName or (type(loc.label) == "string" and loc.label:match("^(.-)%s+" .. EM_DASH)) or nil
	if type(raw) ~= "string" then
		return nil
	end
	local name = raw:gsub("^%s+", ""):gsub("%s+$", ""):lower()
	return name ~= "" and name or nil
end

-- every NPC spot FDJ knows, by lowercased name
local function npcSpots()
	if npcIndex then
		return npcIndex
	end
	npcIndex = {}
	local function add(loc)
		local key = npcKey(loc)
		if key and not npcIndex[key] then
			npcIndex[key] = loc
		end
	end
	for _, loc in ipairs(table_("TURNIN_SPOTS")) do
		add(loc)
	end
	for _, loc in pairs(table_("QUEST_START_MAPS")) do
		add(loc)
	end
	for _, details in pairs(table_("QUEST_PREREQ_DETAILS")) do
		if type(details) == "table" then
			add(details.map)
			add(details.startMap)
			add(details.turninMap)
		end
	end
	for _, dungeon in ipairs(J.Dungeons()) do
		for _, quest in ipairs(dungeon.page.quests or {}) do
			if type(quest) == "table" then
				add(quest.startMap)
				add(quest.turninMap)
			end
		end
	end
	return npcIndex
end

-- "Bashana Runetotem, Elder Rise, Thunder Bluff" -> her spot, if any page knows it
local function spotByName(text, kind)
	if type(text) ~= "string" then
		return nil
	end
	local name = text:match("^([^,(]+)")
	name = name and name:gsub("^%s+", ""):gsub("%s+$", ""):lower()
	if not name or name == "" or name:find("inside", 1, true) then
		return nil
	end
	local spots = npcSpots()
	if spots[name] then
		return spot(spots[name], kind)
	end
	local hit, count = nil, 0
	for key, loc in pairs(spots) do
		if (#key > #name and key:sub(-(#name + 1)) == " " .. name) or (#name > #key and name:sub(-(#key + 1)) == " " .. key) then
			hit, count = loc, count + 1
		end
	end
	return count == 1 and spot(hit, kind) or nil
end

-- where a quest (or chain step) is picked up: {mapID, x, y (0-1), label}
function J.StartSpot(id, details)
	details = details or {}
	local found = spot(details.startMap, "pickup") or spot(details.map, "pickup") or spot(table_("QUEST_START_MAPS")[id], "pickup")
	if found then
		return found
	end
	if details.id then
		local mapped = spot((call("PickUpOnMapSpot", details)), "pickup")
		if mapped then
			return mapped
		end
	end
	if not details.startItem then
		return spotByName(details.pickup, "pickup")
	end
end

function J.TurnInSpot(details, id)
	return spot(details.turninMap, "turnin")
		or spot((call("TurnInSpotFor", { id = id or details.id, turnin = details.turnin, turninMap = details.turninMap })), "turnin")
		or spotByName(details.turnin, "turnin")
end

function J.TurnInInside(details, dungeonName)
	local inside, found = call("TurnInInsideDungeon", details.turnin, dungeonName)
	if found then
		return inside == true
	end
	local text = type(details.turnin) == "string" and details.turnin:lower() or ""
	return text:find("inside", 1, true) ~= nil and not text:find("outside", 1, true)
end

function J.ObjectiveSpot(details)
	return spot(details.objectiveMap, "objective")
end

local function side()
	if ctx and ctx.faction then
		return ctx.faction
	end
	local ok, mine = pcall(UnitFactionGroup, "player")
	return ok and mine or nil
end

-- quests FDJ only names as what follows handing this one in (routeFollow), for this character's side:
-- { { id, name, details } } in order
function J.FollowUps(quest)
	local sides = type(quest) == "table" and type(quest.routeFollow) == "table" and quest.routeFollow
	local follow = sides and sides[side() or ""]
	local list, from = {}, quest
	while type(follow) == "table" and tonumber(follow.id) and #list < 5 do
		local id = tonumber(follow.id)
		local shelved = table_("SHELVED_QUESTS")[id]
		local base = table_("QUEST_PREREQ_DETAILS")[id] or (type(shelved) == "table" and shelved.quest) or {}
		local d = {}
		for k, v in pairs(base) do
			d[k] = v
		end
		d.id, d.name = id, d.name or follow.name
		-- offered by whoever took the one before
		d.pickup = d.pickup or from.turnin
		if not (d.startMap or d.map) then
			d.startMap = J.TurnInSpot(from, from.id)
		end
		if type(follow.turnin) == "table" then
			d.turninMap = d.turninMap or follow.turnin
			if not d.turnin and type(follow.turnin.label) == "string" then
				d.turnin = (follow.turnin.label:gsub("%s*" .. EM_DASH .. "%s*", ", "))
			end
		end
		list[#list + 1] = { id = id, name = d.name or ("Quest " .. id), details = d }
		from, follow = d, follow.next
	end
	return list
end

-- every follow-up of a quest, both sides: { id = name }
local function followIDs(quest)
	local ids = {}
	for _, follow in pairs(type(quest.routeFollow) == "table" and quest.routeFollow or {}) do
		local n = 0
		while type(follow) == "table" and tonumber(follow.id) and n < 5 do
			ids[tonumber(follow.id)] = follow.name
			follow, n = follow.next, n + 1
		end
	end
	return ids
end
J.FollowIDs = followIDs

-- the logged-in character's objectives for a quest in the log: { { text, finished, have, need } }
local function objectives(questID)
	if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then
		return {}
	end
	local ok, list = pcall(C_QuestLog.GetQuestObjectives, questID)
	return ok and type(list) == "table" and list or {}
end

-- what's still to do on a quest in your log, as the game words it ("0/1 Vorrel's Wedding Ring"); nil when it can't say
function J.OpenObjectives(questID)
	if ctx then
		return nil
	end
	local open = {}
	for _, o in ipairs(objectives(questID)) do
		if type(o) == "table" and not o.finished and type(o.text) == "string" and o.text ~= "" then
			open[#open + 1] = o.text
		end
	end
	return open[1] and open or nil
end

-- every objective of a quest in your log, as the game words it: { { text, done } }; nil when it can't say
function J.Objectives(questID)
	if ctx or not J.InLog(questID) then
		return nil
	end
	local all = {}
	for _, o in ipairs(objectives(questID)) do
		if type(o) == "table" and type(o.text) == "string" and o.text ~= "" then
			all[#all + 1] = { text = o.text, done = o.finished == true }
		end
	end
	return all[1] and all or nil
end

local function bossIn(text, dungeon)
	local lower = text:lower()
	for _, boss in ipairs(dungeon and dungeon.page.bosses or {}) do
		local name = type(boss) == "table" and boss.name
		if type(name) == "string" and name ~= "" and lower:find(name:lower(), 1, true) then
			return name .. " slain"
		end
	end
end

-- the quest item an objective names (longest match, so "Kor Gem" can't take "Purified Kor Gem")
local function itemIn(text, items)
	local lower, best = text:lower(), nil
	for _, item in ipairs(items) do
		local name = type(item) == "table" and item[2]
		if type(name) == "string" and name ~= "" and lower:find(name:lower(), 1, true) and (not best or #name > #best[2]) then
			best = item
		end
	end
	return best
end

-- an item's source is this dungeon: marked so, its source text names it (not its entrance), or it drops there
local function itemFrom(item, dungeon)
	if item.dungeon then
		return item.dungeon == dungeon.name
	end
	local source = type(item[4]) == "string" and item[4]:lower()
	if source and not (source:find("outside", 1, true) or source:find("near ", 1, true) or source:find("entrance", 1, true)) then
		local base = (dungeon.name:match("^(.-):") or dungeon.name):lower():gsub("^the ", "")
		if source:find(base, 1, true) then
			return true
		end
	end
	local id = tonumber(item[1])
	for _, boss in ipairs(id and dungeon.page.bosses or {}) do
		for _, loot in ipairs(type(boss) == "table" and boss.loot or {}) do
			if type(loot) == "table" and tonumber(loot[1]) == id then
				return true
			end
		end
	end
	return false
end

local function partIn(text, dungeon, items)
	local boss = bossIn(text, dungeon)
	if boss then
		return boss
	end
	local item = itemIn(text, items)
	return item and itemFrom(item, dungeon) and item[2] or nil
end

-- a quest whose work is spread over several dungeons or wings (Into The Scarlet Monastery, The Test of
-- Righteousness): every objective of this one is done. logID/details: the quest or chain step in the log.
-- Returns what's done here and the dungeons still left, or nil. Your own character only: snapshots keep no objectives
function J.PartDoneHere(quest, dungeonName, logID, details)
	if ctx then
		return nil
	end
	local others = {}
	for _, d in ipairs(J.Dungeons()) do
		if d.name ~= dungeonName then
			for _, q in ipairs(d.page.quests or {}) do
				if type(q) == "table" and q.id == quest.id then
					others[#others + 1] = d
					break
				end
			end
		end
	end
	local here = others[1] and J.Find(dungeonName)
	if not here then
		return nil
	end
	local items = type(details) == "table" and type(details.requiredItems) == "table" and details.requiredItems or {}
	local list = objectives(logID or quest.id)
	-- what this dungeon's objectives say: parts done, or nil when one is open or none are its
	local function partsDone(dungeon)
		local done = {}
		for _, o in ipairs(list) do
			local part = partIn(type(o) == "table" and type(o.text) == "string" and o.text or "", dungeon, items)
			if part then
				if not o.finished then
					return nil
				end
				done[#done + 1] = part
			end
		end
		return done[1] and done or nil
	end
	local done = partsDone(here)
	if not done then
		return nil
	end
	-- a dungeon that lists the quest is left unless its parts are all done, so none is left out
	local left = {}
	for _, d in ipairs(others) do
		if not partsDone(d) then
			left[#left + 1] = d.name
		end
	end
	return done, left
end

-- the heading your quest log files a quest under ("Hillsbrad Foothills"), your own character only
function J.LogHeader(questID)
	if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then
		return nil
	end
	local header
	for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
		local ok, info = pcall(C_QuestLog.GetInfo, i)
		if ok and type(info) == "table" then
			if info.isHeader then
				header = info.title
			elseif info.questID == questID then
				return header
			end
		end
	end
	return nil
end

-- a quest that's all killing: by the game's objective types when it's in your log, else by its wording
local KILL_WORDS = { "^kill ", "^slay ", "^defeat ", "^destroy ", "^hunt ", " slain", " killed" }

function J.IsKill(questID, details)
	local list = objectives(questID)
	if list[1] then
		local kill = false
		for _, o in ipairs(list) do
			if not o.finished then
				if o.type == "monster" then
					kill = true
				else
					return false
				end
			end
		end
		return kill
	end
	local text = type(details) == "table" and type(details.objective) == "string" and details.objective:lower() or ""
	for _, pattern in ipairs(KILL_WORDS) do
		if text:find(pattern) then
			return true
		end
	end
	return false
end

local function itemCount(itemID)
	local get = (C_Item and C_Item.GetItemCount) or GetItemCount
	if not get then
		return 0
	end
	local ok, n = pcall(get, itemID)
	return ok and tonumber(n) or 0
end

-- for a saved character: nil when its snapshot has no item counts (saved before 0.5.1, or an older party member)
function J.ItemCount(itemID)
	if ctx then
		return type(ctx.items) == "table" and (ctx.items[itemID] or 0) or nil
	end
	return itemCount(itemID)
end

-- items the journal says to grab on the way (next to the quest giver, say): { itemID, name, count, spot }
function J.RoutePickups(quest)
	local list = {}
	for _, entry in ipairs(type(quest.routePickups) == "table" and quest.routePickups or {}) do
		local map = type(entry) == "table" and entry.map
		if map and map.pickUp and map.mapID and tonumber(entry[1]) then
			-- labels read "Item name <em dash> Place"
			local place = type(map.label) == "string" and map.label:match("\226\128\148%s*(.+)$") or nil
			list[#list + 1] = { itemID = tonumber(entry[1]), name = tostring(entry[2] or "item"), count = tonumber(entry[3]) or 1,
				place = place, spot = { mapID = map.mapID, x = map.x, y = map.y, label = place } }
		end
	end
	return list
end

-- the ones not carried yet; true second when the bags aren't known, with every item listed
function J.MissingRouteItems(quest)
	local missing, unknown = {}, false
	for _, item in ipairs(J.RoutePickups(quest)) do
		local have = J.ItemCount(item.itemID)
		if have == nil then
			unknown = true
		end
		if not have or have < item.count then
			missing[#missing + 1] = item
		end
	end
	return missing, unknown
end

-- any quest in your log that needs items grabbed on the way: bag changes matter then
function J.RouteItemsInLog()
	for _, dungeon in ipairs(J.Dungeons()) do
		for _, quest in ipairs(dungeon.page.quests or {}) do
			if type(quest) == "table" and quest.routePickups and J.InLog(quest.id) then
				return true
			end
		end
	end
	return false
end

-- items a quest needs in the bags: the ones grabbed on the way, and the ones that start a quest
local tracked
function J.TrackedItems()
	if not tracked then
		local dungeons = J.Dungeons()
		if not dungeons[1] then
			return {}
		end
		tracked = {}
		local seen = {}
		local function add(id)
			id = tonumber(id)
			if id and not seen[id] then
				seen[id] = true
				tracked[#tracked + 1] = id
			end
		end
		for _, dungeon in ipairs(dungeons) do
			for _, quest in ipairs(dungeon.page.quests or {}) do
				if type(quest) == "table" then
					for _, entry in ipairs(type(quest.routePickups) == "table" and quest.routePickups or {}) do
						add(type(entry) == "table" and entry[1])
					end
					add(type(quest.startItem) == "table" and quest.startItem[1])
				end
			end
		end
		table.sort(tracked)
	end
	return tracked
end

-- how many of each you carry now: { [itemID] = count }, carried ones only
function J.CarriedItems()
	local items = {}
	for _, id in ipairs(J.TrackedItems()) do
		local n = itemCount(id)
		if n > 0 then
			items[id] = n
		end
	end
	return items
end

function J.CarriedSignature(items)
	local parts = {}
	for _, id in ipairs(J.TrackedItems()) do
		if items[id] then
			parts[#parts + 1] = id .. "x" .. items[id]
		end
	end
	return table.concat(parts, ",")
end

local function objectiveFor(list, name)
	for _, o in ipairs(list) do
		if type(o.text) == "string" and name and o.text:find(name, 1, true) then
			return o
		end
	end
end

-- Where each part of a chain step's work happens, as FDJ knows it: { { key, name, spot, done, have, need } }.
-- Its per-objective goals (item, count, spot) first, else required items with a drop spot, else a list of
-- spots to visit; nil when it has none of these.
function J.StepGoals(questID, details)
	details = details or J.StepDetails(questID)
	local list = objectives(questID)
	local goals = {}
	local function itemGoal(i, itemID, name, need, where)
		local o = objectiveFor(list, name)
		local have = o and tonumber(o.numFulfilled) or itemCount(itemID)
		need = (o and tonumber(o.numRequired)) or tonumber(need) or 1
		local done = (o and o.finished) or have >= need
		goals[#goals + 1] = { key = questID .. ":" .. i, name = name, spot = spot(where, "objective"), done = done == true,
			have = math.min(have, need), need = need, item = true }
	end
	if type(details.routeGoals) == "table" and details.routeGoals[1] then
		local names = {}
		for _, item in ipairs(type(details.requiredItems) == "table" and details.requiredItems or {}) do
			if type(item) == "table" and item[1] then
				names[item[1]] = item[2]
			end
		end
		for i, goal in ipairs(details.routeGoals) do
			if type(goal) == "table" and goal[1] then
				local name = names[goal[1]] or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(goal[1])) or ("Item " .. goal[1])
				itemGoal(i, goal[1], name, goal[2], goal.spot)
			end
		end
	elseif type(details.requiredItems) == "table" then
		for i, item in ipairs(details.requiredItems) do
			if type(item) == "table" and item[1] and type(item.map) == "table" then
				itemGoal(i, item[1], item[2], nil, item.map)
			end
		end
	end
	if not goals[1] and type(details.objectiveSpots) == "table" then
		-- spots to visit: the game's objectives in the same order tick them off, else the whole step does
		local count = 0
		for _ in ipairs(details.objectiveSpots) do
			count = count + 1
		end
		local finished = J.Finished(questID)
		for i, where in ipairs(details.objectiveSpots) do
			local o = #list == count and list[i] or nil
			goals[#goals + 1] = { key = questID .. ":s" .. i, name = type(where) == "table" and where.label or ("Spot " .. i),
				spot = spot(where, "objective"), done = (o and o.finished == true) or finished }
		end
	end
	return goals[1] and goals or nil
end

function J.EntranceSpot(dungeon)
	return spot(dungeon.page.entrance, "entrance")
end

-- what's left of a quest in your log happens away from the dungeon: the game marks it on the entrance's
-- zone map, well clear of the entrance ("speak with someone in Ratchet"). Only that map: inside, the
-- dungeon's own map would mark work that is in there
function J.WorkOutside(questID, dungeonName)
	local dungeon = J.Find(dungeonName)
	local door = dungeon and J.EntranceSpot(dungeon)
	if not (door and C_QuestLog and C_QuestLog.GetQuestsOnMap) then
		return false
	end
	local ok, list = pcall(C_QuestLog.GetQuestsOnMap, door.mapID)
	for _, entry in ipairs(ok and type(list) == "table" and list or {}) do
		if entry.questID == questID and entry.x and entry.y then
			local dx, dy = entry.x - door.x, entry.y - door.y
			return dx * dx + dy * dy > 0.05 * 0.05, { mapID = door.mapID, x = entry.x, y = entry.y, kind = "objective" }
		end
	end
	return false
end

-- can this quest be shared at all (FDJ's audited list, else the game's own answer)
function J.IsShareable(id)
	local ok, found = call("IsQuestShareable", id)
	if found then
		return ok == true
	end
	if C_QuestLog and C_QuestLog.IsPushableQuest then
		local okPush, pushable = pcall(C_QuestLog.IsPushableQuest, id)
		return okPush and pushable == true
	end
	return false
end

-- shares a quest in your log with your group, as the quest log's Share button does
function J.ShareQuest(id)
	local _, found = call("ShareQuestByID", id)
	if found then
		return
	end
	if C_QuestLog and C_QuestLog.SetSelectedQuest then
		pcall(C_QuestLog.SetSelectedQuest, id)
	end
	if QuestLogPushQuest then
		pcall(QuestLogPushQuest)
	end
end

function J.HasQuestLog()
	return type(QuestMapFrame_OpenToQuestDetails) == "function"
end

-- the game's own quest log on a quest in your log; opening the map mid-fight can taint it, so after the fight
local waitingQuest, combatWatch
function J.OpenInQuestLog(questID)
	if not (questID and logIndex(questID) and J.HasQuestLog()) then
		return false
	end
	if InCombatLockdown and InCombatLockdown() then
		if not combatWatch then
			combatWatch = CreateFrame("Frame")
			combatWatch:SetScript("OnEvent", function(self)
				self:UnregisterEvent("PLAYER_REGEN_ENABLED")
				local id = waitingQuest
				waitingQuest = nil
				if id and logIndex(id) then
					pcall(QuestMapFrame_OpenToQuestDetails, id)
					if ns.KeepBehindMap then
						ns.KeepBehindMap()
					end
				end
			end)
		end
		waitingQuest = questID
		combatWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
		ns.Print("Your quest log opens on " .. J.QuestName(questID) .. " after the fight.")
		return true
	end
	local ok = pcall(QuestMapFrame_OpenToQuestDetails, questID)
	if ns.KeepBehindMap then
		ns.KeepBehindMap()
	end
	return ok
end

-- opens FDJ on the quest, or on a chain step of it
function J.OpenQuest(dungeonName, questID, stepID)
	local frame = _G.ForeverDungeonJournalFrame
	if frame and not frame:IsShown() then
		frame:Show()
	end
	if stepID then
		local _, found = call("OpenQuestChainStep", dungeonName, questID, stepID)
		if found then
			return true
		end
	end
	local _, found = call("OpenQuestPage", dungeonName, questID)
	return found
end

local function squash(text)
	return (tostring(text or ""):lower():gsub("[^%w]", ""))
end

-- "bfd", "smgy", "Blackfathom", "zul farrak" -> a dungeon: FDJ's short names, then names
function J.FindDungeon(query)
	local q = squash(query)
	if q == "" then
		return nil
	end
	local list = J.Dungeons()
	for _, dungeon in ipairs(list) do
		if squash(dungeon.name) == q then
			return dungeon
		end
	end
	for name, aliases in pairs(table_("DUNGEON_SEARCH_ALIASES")) do
		for _, alias in ipairs(type(aliases) == "table" and aliases or {}) do
			if squash(alias) == q then
				local dungeon = J.Find(name)
				if dungeon then
					return dungeon
				end
			end
		end
	end
	for _, dungeon in ipairs(list) do
		local name = squash(dungeon.name)
		if name:sub(1, #q) == q or squash(dungeon.name:gsub("^The ", "")):sub(1, #q) == q then
			return dungeon
		end
	end
	for _, dungeon in ipairs(list) do
		if squash(dungeon.name):find(q, 1, true) then
			return dungeon
		end
	end
end

-- a search box query: the dungeon's name, one of FDJ's short names for it, or one of its quests
function J.MatchesQuery(dungeon, query)
	local q = squash(query)
	if q == "" then
		return true
	end
	if squash(dungeon.name):find(q, 1, true) then
		return true
	end
	for _, alias in ipairs(table_("DUNGEON_SEARCH_ALIASES")[dungeon.name] or {}) do
		if squash(alias):sub(1, #q) == q then
			return true
		end
	end
	for _, quest in ipairs(dungeon.page.quests or {}) do
		if type(quest) == "table" and squash(quest.name):find(q, 1, true) then
			return true
		end
	end
	return false
end

-- the dungeons the current instance may be: FDJ splits wings into pages ("Scarlet Monastery: Library")
function J.DungeonsForInstance()
	local ok, name, instanceType = pcall(GetInstanceInfo)
	if not ok or (instanceType ~= "party" and instanceType ~= "raid") or type(name) ~= "string" then
		return {}
	end
	local matches, lower = {}, name:lower()
	for _, dungeon in ipairs(J.Dungeons()) do
		local full = dungeon.name:lower()
		local base = full:match("^(.-):") or full
		if full == lower or base == lower or base:gsub("^the ", "") == lower:gsub("^the ", "") then
			matches[#matches + 1] = dungeon
		end
	end
	-- several wings: the one FDJ places you in goes first
	if #matches > 1 then
		local here = call("CurrentDungeon")
		for i, dungeon in ipairs(matches) do
			if dungeon.name == here then
				table.insert(matches, 1, table.remove(matches, i))
				break
			end
		end
	end
	return matches, name
end

-- the Scarlet Monastery wing you're in, only when FDJ is sure (room name, or remembered this visit); second value: in SM
function J.SureWing()
	local t = fdj()
	if not (t and type(t.InScarletMonastery) == "function" and type(t.ResolveScarletWing) == "function") then
		return nil
	end
	local okIn, inside = pcall(t.InScarletMonastery)
	if not okIn or not inside then
		return nil
	end
	local ok, wing, _, certain = pcall(t.ResolveScarletWing)
	if ok and certain and type(wing) == "string" and J.Find(wing) then
		return wing, true
	end
	return nil, true
end

-- FDJ's own read of where you are, for the debug report
function J.DescribeLocation()
	return (call("DescribeLocation"))
end
