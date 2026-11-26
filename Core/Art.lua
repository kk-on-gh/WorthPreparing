local ns = WorthPreparing

-- Dungeon banners from Blizzard's own art only: each dungeon's loading screen, by file ID.
-- Forever's client has no journal or Dungeon Finder art for its new dungeons, and their loading
-- screens have no path, only an ID. Unknown dungeons fall back to the journal, the Dungeon
-- Finder, then a loading screen by path.
local A = {}
ns.Art = A

-- Blizzard file IDs and image geometry from Polestar's Dungeons/Art.lua (GPL-3.0), read from the
-- Forever client's Map and LoadingScreens tables. Classic screens: a 4:3 picture in a square
-- texture, painted between the logo band and the parchment. Forever's: 2992x1684, picture in rows 266-1418.
local CLASSIC = { crop = { 0, 1, 0.17, 0.80 }, aspect = 4 / 3 }
local FOREVER = { crop = { 0, 1, 266 / 1684, 1418 / 1684 }, aspect = 2992 / 1684 }
local SCREENS = {
	["Ragefire Chasm"] = { 131862, CLASSIC },
	["Wailing Caverns"] = { 131882, CLASSIC },
	["The Deadmines"] = { 131833, CLASSIC },
	["Shadowfang Keep"] = { 131869, CLASSIC },
	["Blackfathom Deeps"] = { 131823, CLASSIC },
	["The Stockade"] = { 131870, CLASSIC },
	["Gnomeregan"] = { 131841, CLASSIC },
	["Razorfen Kraul"] = { 131865, CLASSIC },
	["Scarlet Monastery"] = { 131852, CLASSIC },
	["Razorfen Downs"] = { 131864, CLASSIC },
	["Uldaman"] = { 131876, CLASSIC },
	["Zul'Farrak"] = { 131885, CLASSIC },
	["Maraudon"] = { 131850, CLASSIC },
	["Sunken Temple"] = { 131872, CLASSIC },
	["Blackrock Depths"] = { 131824, CLASSIC },
	["Lower Blackrock Spire"] = { 131825, CLASSIC },
	["Upper Blackrock Spire"] = { 131825, CLASSIC },
	["Dire Maul"] = { 131835, CLASSIC },
	["Stratholme"] = { 131871, CLASSIC },
	["Scholomance"] = { 131868, CLASSIC },
	["Hall of Thanes"] = { 7963781, FOREVER },
	["Ruins of Lordaeron"] = { 7963782, FOREVER },
	["Excavation Site"] = { 7963777, FOREVER },
	["City of Dalaran"] = { 7963775, FOREVER },
	["The Drowned City"] = { 7963741, FOREVER },
	["Krol'dok Stronghold"] = { 7963780, FOREVER },
	["Alcaz Prison"] = { 7963734, FOREVER },
	["Blackmaw Hold"] = { 7963784, FOREVER },
	["Shaper's Terrace"] = { 7963783, FOREVER },
}

local function knownScreen(dungeonName)
	return SCREENS[dungeonName] or SCREENS[dungeonName:match("^(.-):") or ""]
end

-- the used part of each texture, as Blizzard's journal crops it; aspect is the whole texture's
local KINDS = {
	{ field = "lore", crop = { 0, 0.7617187, 0, 0.65625 }, aspect = 1 },
	{ field = "bg", crop = { 0, 0.76953125, 0, 0.830078125 }, aspect = 1 },
	{ field = "button", crop = { 0, 0.68359375, 0, 0.7421875 }, aspect = 2 },
}
local SCREEN_CROP = { 0, 1, 0.1, 0.9 }
local FINDER_CROP, FINDER_ASPECT = { 0, 1, 0, 1 }, 2
local FINDER_MAX_ID = 4000

local ALIASES = {
	["temple of atalhakkar"] = "sunken temple",
	["stormwind stockade"] = "stockade",
}
local SKIP_WORDS = { the = true, of = true, ["and"] = true }

local journal -- { { name, key, words, lore, bg, button, tier, id } }
local finder -- { { name, key, words, art, id } }
local cache = {}

local function norm(name)
	if type(name) ~= "string" then
		return nil
	end
	local n = name:lower():gsub("[^%w%s]", " "):gsub("%s+", " "):gsub("^%s", ""):gsub("%s$", ""):gsub("^heroic ", ""):gsub("^the ", "")
	return ALIASES[n] or n
end

-- "Halls of the Thanes" -> { hall, thane }
local function words(key)
	local set, count = {}, 0
	for word in key:gmatch("%S+") do
		if not SKIP_WORDS[word] then
			if #word > 3 then
				word = word:gsub("s$", "")
			end
			set[word] = true
			count = count + 1
		end
	end
	return set, count
end

local function subset(a, b)
	for word in pairs(a) do
		if not b[word] then
			return false
		end
	end
	return true
end

local function usable(art)
	return art ~= nil and art ~= 0 and art ~= ""
end

local function scanJournal()
	local found = {}
	if not (EJ_GetInstanceByIndex and EJ_GetInstanceInfo) then
		return found
	end
	local okTier, current = pcall(function() return EJ_GetCurrentTier and EJ_GetCurrentTier() end)
	local tiers = 1
	if EJ_GetNumTiers and EJ_SelectTier then
		local ok, n = pcall(EJ_GetNumTiers)
		tiers = ok and tonumber(n) or 1
	end
	for tier = 1, tiers do
		if EJ_SelectTier then
			pcall(EJ_SelectTier, tier)
		end
		for index = 1, 200 do
			local ok, id, name = pcall(EJ_GetInstanceByIndex, index, false)
			if not ok or not id then
				break
			end
			local okInfo, _, _, bg, button, lore = pcall(EJ_GetInstanceInfo, id)
			local key = norm(name)
			if key then
				local set, count = words(key)
				found[#found + 1] = {
					name = name, key = key, words = set, count = count, tier = tier, id = id,
					lore = okInfo and usable(lore) and lore or nil,
					bg = okInfo and usable(bg) and bg or nil,
					button = okInfo and usable(button) and button or nil,
				}
			end
		end
	end
	if okTier and current and EJ_SelectTier then
		pcall(EJ_SelectTier, current)
	end
	return found
end

local function getJournal()
	if not journal then
		local found = scanJournal()
		-- empty: the journal may not be ready yet, so ask again next time
		if #found > 0 then
			journal = found
		end
		return found
	end
	return journal
end

-- the Dungeon Finder's dungeons and their backgrounds (GetLFGDungeonInfo's 11th value)
local function getFinder()
	if finder then
		return finder
	end
	finder = {}
	if not GetLFGDungeonInfo then
		return finder
	end
	local seen = {}
	for id = 1, FINDER_MAX_ID do
		local ok, name, _, _, _, _, _, _, _, _, _, art = pcall(GetLFGDungeonInfo, id)
		local key = ok and norm(name)
		if key and usable(art) and not seen[key] then
			seen[key] = true
			local set, count = words(key)
			finder[#finder + 1] = { name = name, key = key, words = set, count = count, art = art, id = id }
		end
	end
	return finder
end

-- exact name, then every word of one in the other ("Alcaz Prison" / "Alcaz Island Prison"),
-- then a wing's parent ("Scarlet Monastery: Library" -> "Scarlet Monastery")
local function match(list, dungeonName)
	local full = norm(dungeonName)
	local base = norm(dungeonName:match("^(.-):") or dungeonName)
	for _, entry in ipairs(list) do
		if entry.key == full then
			return entry
		end
	end
	local fullWords, fullCount = words(full)
	for _, entry in ipairs(list) do
		local shorter = math.min(fullCount, entry.count)
		if shorter > 0 and (subset(fullWords, entry.words) or subset(entry.words, fullWords))
			and (shorter > 1 or #entry.key >= 6 and #full >= 6) then
			return entry
		end
	end
	for _, entry in ipairs(list) do
		if entry.key == base then
			return entry
		end
	end
end

local function journalEntry(dungeonName)
	return match(getJournal(), dungeonName)
end

-- "Interface\Glues\LoadingScreens\LoadScreen<Name>", only when the client has the file
local function loadingScreen(dungeonName)
	if not GetFileIDFromPath then
		return nil
	end
	local base = (dungeonName:match("^(.-):") or dungeonName):gsub("^The ", "")
	local squashed = base:gsub("[^%w]", "")
	local candidates = { squashed, "The" .. squashed }
	if squashed == "Stockade" then
		candidates[#candidates + 1] = "StormwindStockade"
	end
	for _, name in ipairs(candidates) do
		local path = "Interface\\Glues\\LoadingScreens\\LoadScreen" .. name
		local ok, id = pcall(GetFileIDFromPath, path)
		if ok and id then
			return path
		end
	end
end

local function resolve(dungeonName)
	local known = knownScreen(dungeonName)
	if known then
		return { known[1], known[2].crop, known[2].aspect, "loading screen", nil }
	end
	local entry = journalEntry(dungeonName)
	if entry and entry.lore then
		return { entry.lore, KINDS[1].crop, KINDS[1].aspect, "journal lore", entry }
	end
	local found = match(getFinder(), dungeonName)
	if found then
		return { found.art, FINDER_CROP, FINDER_ASPECT, "dungeon finder", found }
	end
	if entry then
		for _, kind in ipairs(KINDS) do
			if entry[kind.field] then
				return { entry[kind.field], kind.crop, kind.aspect, "journal " .. kind.field, entry }
			end
		end
	end
	local screen = loadingScreen(dungeonName)
	if screen then
		return { screen, SCREEN_CROP, 4 / 3, "loading screen", entry }
	end
	return { nil, nil, nil, "none", entry }
end

-- art, crop {l, r, t, b}, aspect (width / height of the whole texture); nil when there's none
function A.ForDungeon(dungeonName)
	local hit = cache[dungeonName]
	if not hit then
		hit = resolve(dungeonName)
		if hit[1] or journal then
			cache[dungeonName] = hit
		end
	end
	return hit[1], hit[2], hit[3]
end

-- /wprep art: what the journal has and what each dungeon got, kept in SavedVariables for a look later
function A.Report()
	journal, finder, cache = nil, nil, {}
	local list = getJournal()
	local report = { journal = {}, finder = {}, dungeons = {} }
	for _, entry in ipairs(list) do
		report.journal[#report.journal + 1] = string.format("tier %d  id %s  %s  lore=%s bg=%s button=%s",
			entry.tier, tostring(entry.id), tostring(entry.name), tostring(entry.lore), tostring(entry.bg), tostring(entry.button))
	end
	for _, entry in ipairs(getFinder()) do
		report.finder[#report.finder + 1] = string.format("id %d  %s  art=%s", entry.id, tostring(entry.name), tostring(entry.art))
	end
	local none = {}
	for _, dungeon in ipairs(ns.Journal.Dungeons()) do
		local hit = resolve(dungeon.name)
		local matched = hit[5] and (" (matched: " .. tostring(hit[5].name) .. ")") or ""
		report.dungeons[#report.dungeons + 1] = dungeon.name .. ": " .. hit[4] .. " " .. tostring(hit[1]) .. matched
		if not hit[1] then
			none[#none + 1] = dungeon.name .. matched
		end
	end
	ns.db.artReport = report
	ns.Print("Blizzard's journal lists " .. #report.journal .. " dungeons, the Dungeon Finder " .. #report.finder .. ". " .. #none .. " of ours have no art"
		.. (#none > 0 and (": " .. table.concat(none, ", ")) or "") .. ".")
	ns.Print("Full list saved for Claude to read after a /reload.")
end
