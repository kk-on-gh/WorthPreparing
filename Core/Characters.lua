local ns = WorthPreparing
local J = ns.Journal

-- A snapshot of each character, kept current while it's logged in and written out by the game at
-- logout or /reload: { key, guid, name, surname, realm, class, race, faction, level, updated,
-- completed = { [id] = true }, log = { [id] = finished }, items = { [itemID] = count } }. Only the quests the
-- dungeons need are kept, and only the items they need in the bags (J.TrackedItems).
-- Keyed by GUID, which survives a rename; the name is only a label, refreshed at each login.
local C = {}
ns.Characters = C

local function store()
	ns.db.characters = ns.db.characters or {}
	return ns.db.characters
end

-- pretend characters for /wprep demo: this session only, never saved
local demo

-- Forever names are "Name Surname": UnitName("player") gives both
local usesSurnames = Constants ~= nil and Constants.CharacterNameSeparatorConsts ~= nil

local function playerGUID()
	local ok, guid = pcall(UnitGUID, "player")
	if not ok or type(guid) ~= "string" or guid == "" then
		return nil
	end
	if issecretvalue and issecretvalue(guid) then
		return nil
	end
	return guid
end

function C.CurrentKey()
	local name, second = UnitName("player")
	local surname = usesSurnames and type(second) == "string" and second ~= "" and second or nil
	local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or ""
	if not name or name == "" then
		return nil
	end
	local guid = playerGUID()
	return guid or (name .. (surname and (" " .. surname) or "") .. "-" .. realm), name, realm, surname, guid
end

local function readLog()
	local log = {}
	if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then
		return log
	end
	for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
		local ok, info = pcall(C_QuestLog.GetInfo, i)
		if ok and type(info) == "table" and info.questID and info.questID > 0 and not info.isHeader then
			log[info.questID] = J.Finished(info.questID)
		end
	end
	return log
end

-- the logged-in character, read live (J must not be answering for a saved one)
function C.Update()
	local key, name, realm, surname, guid = C.CurrentKey()
	if not key or not J.Available() or J.Character() then
		return
	end
	-- saved by name before GUIDs were the key: this character's old entry moves over
	if guid then
		local hidden, moving = ns.GetSettings().rosterHidden, {}
		for oldKey, old in pairs(store()) do
			if oldKey ~= key and type(old) == "table" and not old.guid and old.name == name and old.realm == realm
				and (old.surname == nil or old.surname == surname) then
				moving[#moving + 1] = oldKey
			end
		end
		for _, oldKey in ipairs(moving) do
			local old = store()[oldKey]
			store()[oldKey] = nil
			if not store()[key] then
				old.key, old.guid = key, guid
				store()[key] = old
			end
			if hidden[oldKey] then
				hidden[key], hidden[oldKey] = true, nil
			end
		end
	end
	local live = C.ReadLive()
	-- the game can answer "not done" for everything while quest data isn't loaded (and as you log
	-- out): never let an empty read replace a snapshot that had quests in it
	local old = store()[key]
	if not next(live.completed) and old and type(old.completed) == "table" and next(old.completed) then
		live.completed = old.completed
		live.stale = true
	end
	store()[key] = live
	ns.Readiness.Invalidate()
	if ns.Debug then
		local done, inLog = 0, 0
		for _ in pairs(live.completed) do
			done = done + 1
		end
		for _ in pairs(live.log) do
			inLog = inLog + 1
		end
		ns.Debug.Log("snapshot", done .. " quests done, " .. inLog .. " in log" .. (live.stale and " (empty read, kept the old ones)" or ""))
	end
	return not live.stale
end

-- quest data can still be loading a few seconds in: try again if it came back empty
function C.UpdateAtLogin(tries)
	tries = tries or 0
	local ok, fresh = pcall(C.Update)
	if ok and fresh == false and tries < 5 then
		C_Timer.After(10, function() C.UpdateAtLogin(tries + 1) end)
	elseif ns.Guide and ns.Guide.ResumeSaved then
		-- quest data is in (or as in as it gets): a guide from before the reload can carry on
		pcall(ns.Guide.ResumeSaved)
	end
end

-- the logged-in character as a snapshot, read now
function C.ReadLive()
	local key, name, realm, surname, guid = C.CurrentKey()
	local _, class = UnitClass("player")
	local raceName, race = UnitRace("player")
	local completed = {}
	for _, id in ipairs(J.AllQuestIDs()) do
		if J.TurnedIn(id) then
			completed[id] = true
		end
	end
	return {
		key = key, guid = guid, name = name, surname = surname, realm = realm, class = class, race = race, raceName = raceName,
		faction = UnitFactionGroup("player"), level = ns.PlayerLevel(), updated = time(),
		completed = completed, log = readLog(), items = J.CarriedItems(),
	}
end

local pending = false

-- quest events come in bursts
function C.UpdateSoon()
	if pending then
		return
	end
	pending = true
	C_Timer.After(2, function()
		pending = false
		pcall(C.Update)
	end)
end

function C.Get(key)
	return store()[key] or (demo and demo[key])
end

local function all()
	local list = {}
	for key, snapshot in pairs(store()) do
		if type(snapshot) == "table" then
			list[key] = snapshot
		end
	end
	for key, snapshot in pairs(demo or {}) do
		list[key] = snapshot
	end
	return list
end

-- "Kerulia", or "Kerulia Stone" with full names on, or when another character shares the first name
function C.Name(snapshot)
	if not snapshot.surname then
		return snapshot.name
	end
	local full = snapshot.name .. " " .. snapshot.surname
	if ns.GetSettings().fullNames then
		return full
	end
	for key, other in pairs(all()) do
		if key ~= snapshot.key and other.name == snapshot.name then
			return full
		end
	end
	return snapshot.name
end

function C.IsCurrent(key)
	return key ~= nil and key == C.CurrentKey()
end

-- every saved character: the one logged in first, the rest by level, then name
function C.List(includeHidden)
	local hidden = ns.GetSettings().rosterHidden
	local current = C.CurrentKey()
	local list = {}
	for key, snapshot in pairs(all()) do
		if includeHidden or not hidden[key] or key == current then
			list[#list + 1] = snapshot
		end
	end
	table.sort(list, function(a, b)
		if (a.key == current) ~= (b.key == current) then
			return a.key == current
		end
		if (a.level or 0) ~= (b.level or 0) then
			return (a.level or 0) > (b.level or 0)
		end
		return a.key < b.key
	end)
	return list
end

function C.HiddenCount()
	local count = 0
	for key in pairs(ns.GetSettings().rosterHidden) do
		if C.Get(key) and not C.IsCurrent(key) then
			count = count + 1
		end
	end
	return count
end

function C.SetHidden(key, hidden)
	ns.GetSettings().rosterHidden[key] = hidden or nil
end

function C.Forget(key)
	store()[key] = nil
	if demo then
		demo[key] = nil
	end
	ns.GetSettings().rosterHidden[key] = nil
	ns.ForgetDungeonHiding(key)
	if ns.db.guides then
		ns.db.guides[key] = nil
	end
end

local DEMO = {
	{ "Aldric", "Stone", "WARRIOR", "Human", "Alliance", 18 }, { "Aldric", "Brook", "PALADIN", "Dwarf", "Alliance", 34 },
	{ "Brannor", "Ashfall", "HUNTER", "Dwarf", "Alliance", 27 }, { "Cyrene", "Vale", "MAGE", "Human", "Alliance", 41 },
	{ "Dorrik", "Gale", "SHAMAN", "Orc", "Horde", 22 }, { "Ellowyn", "Thorne", "DRUID", "NightElf", "Alliance", 49 },
	{ "Fenmar", "Crow", "ROGUE", "Scourge", "Horde", 30 }, { "Gruuk", "Ironhide", "WARRIOR", "Tauren", "Horde", 56 },
	{ "Hesper", "Lane", "PRIEST", "NightElf", "Alliance", 25 }, { "Isolde", "Marsh", "WARLOCK", "Gnome", "Alliance", 38 },
	{ "Jorund", "Pike", "HUNTER", "Troll", "Horde", 60 }, { "Kaela", "Frost", "MAGE", "Scourge", "Horde", 45 },
}

-- fills the Roster with pretend characters until the next /reload, to see how it handles many
function C.ToggleDemo()
	if demo then
		for key in pairs(demo) do
			ns.GetSettings().rosterHidden[key] = nil
		end
		demo = nil
		ns.Readiness.Invalidate()
		return false
	end
	demo = {}
	local ids = J.AllQuestIDs()
	for i, d in ipairs(DEMO) do
		local key = d[1] .. " " .. d[2] .. "-Demo"
		local completed, log = {}, {}
		for n, id in ipairs(ids) do
			local roll = (n * 7 + i * 13) % 10
			if roll < 4 then
				completed[id] = true
			elseif roll == 4 then
				log[id] = (n + i) % 2 == 0
			end
		end
		demo[key] = {
			key = key, name = d[1], surname = d[2], realm = "Demo", class = d[3], race = d[4], raceName = d[4],
			faction = d[5], level = d[6], updated = time() - i * 3600 * 7, completed = completed, log = log, items = {}, demo = true,
		}
	end
	ns.Readiness.Invalidate()
	return true
end

function C.ClassColor(snapshot)
	local color = snapshot and snapshot.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[snapshot.class]
	if color then
		return color.r, color.g, color.b
	end
	return 1, 1, 1
end

-- "Kerulia, level 27 Night Elf Druid"
function C.Describe(snapshot)
	local class = snapshot.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[snapshot.class]
	local race = snapshot.raceName
	local parts = { "level " .. tostring(snapshot.level or "?") }
	if race then
		parts[#parts + 1] = race
	end
	if class then
		parts[#parts + 1] = class
	end
	return C.Name(snapshot) .. ", " .. table.concat(parts, " ")
end
