local ns = WorthPreparing

local function fillDefaults(target, defaults)
	for key, value in pairs(defaults) do
		if type(value) == "table" then
			if type(target[key]) ~= "table" then
				target[key] = {}
			end
			fillDefaults(target[key], value)
		elseif target[key] == nil then
			target[key] = value
		end
	end
end

function ns.InitDatabase()
	if type(WorthPreparingDB) ~= "table" then
		WorthPreparingDB = {}
	end
	fillDefaults(WorthPreparingDB, ns.Defaults)
	ns.db = WorthPreparingDB
	-- 0.2: the Guide Me window is on for everyone once, test builds' "off" included; after that it's your call
	if not ns.db.guideWindowOn then
		ns.db.guideWindowOn = true
		ns.db.settings.guideWindow = true
	end
	-- 0.4 test builds kept these account-wide; hiding is per character now
	ns.db.settings.hiddenDungeons, ns.db.settings.shownDungeons = nil, nil
end

function ns.GetSettings()
	return ns.db.settings
end

-- per character (GUID key), by FDJ page name: hidden by hand, and shown again by hand (the hide options pass those over).
-- key nil = the character you're playing
local NONE = { hidden = {}, shown = {} }

local function hiding(key, create)
	key = key or ns.Characters.CurrentKey()
	local all = ns.db.dungeonHiding
	local entry = key and all and all[key]
	if not entry and create and key then
		ns.db.dungeonHiding = all or {}
		entry = { hidden = {}, shown = {} }
		ns.db.dungeonHiding[key] = entry
	end
	return entry or NONE
end

function ns.IsDungeonHidden(name, key)
	return name ~= nil and hiding(key).hidden[name] == true
end

-- the hidden set itself, for listing (don't change it)
function ns.HiddenDungeons(key)
	return hiding(key).hidden
end

-- hidden by hand, or by "Hide finished dungeons" / "Hide dungeons with no quests" for this result
function ns.IsDungeonListHidden(dungeon, result, key)
	local h, s = hiding(key), ns.db.settings
	if h.hidden[dungeon.name] then
		return true
	end
	if h.shown[dungeon.name] or not result then
		return false
	end
	return (s.hideFinished and result.verdict == "done") or (s.hideNoQuests and result.verdict == "none") or false
end

local function hidingChanged(key)
	if not key or ns.Characters.IsCurrent(key) then
		ns.Party.HiddenChanged()
	end
	ns.RefreshAll()
end

function ns.SetDungeonHidden(name, hidden, key)
	local h = hiding(key, true)
	if h == NONE then
		return
	end
	h.hidden[name] = hidden and true or nil
	h.shown[name] = (not hidden) and true or nil
	ns.Debug.Log("list", (hidden and "hid " or "unhid ") .. tostring(name) .. (key and (" for " .. tostring(key)) or ""))
	hidingChanged(key)
end

function ns.HiddenDungeonCount(key)
	local count = 0
	for _ in pairs(hiding(key).hidden) do
		count = count + 1
	end
	return count
end

function ns.UnhideAllDungeons(key)
	local h = hiding(key)
	if h == NONE then
		return
	end
	for name in pairs(h.hidden) do
		h.shown[name] = true
	end
	wipe(h.hidden)
	ns.Debug.Log("list", "unhid every dungeon")
	hidingChanged(key)
end

function ns.ForgetDungeonHiding(key)
	if ns.db.dungeonHiding then
		ns.db.dungeonHiding[key] = nil
	end
end

function ns.GetLastSeenVersion()
	return ns.db.lastSeenVersion
end

function ns.SetLastSeenVersion(version)
	ns.db.lastSeenVersion = version
end

-- the tour is offered once per account
function ns.WasTourOffered()
	return ns.db.tourOffered == true
end

function ns.MarkTourOffered()
	ns.db.tourOffered = true
end

-- add-ons that contribute to About (UI/API.lua): the version last seen of each, by its id
function ns.PluginSeenVersion(id)
	return ns.db.pluginSeen and ns.db.pluginSeen[id]
end

function ns.SetPluginSeenVersion(id, version)
	ns.db.pluginSeen = ns.db.pluginSeen or {}
	ns.db.pluginSeen[id] = version
end

-- a version's "what's new" tour button glows until it's been shown once
function ns.WasFeatureTourSeen(version)
	return ns.db.seenFeatureTours ~= nil and ns.db.seenFeatureTours[version] == true
end

function ns.MarkFeatureTourSeen(version)
	ns.db.seenFeatureTours = ns.db.seenFeatureTours or {}
	ns.db.seenFeatureTours[version] = true
end

function ns.ResetUISettings()
	local settings = ns.GetSettings()
	settings.windowPoint, settings.windowRelativePoint, settings.windowX, settings.windowY = nil, nil, nil, nil
	settings.windowWidth, settings.windowHeight = nil, nil
	settings.uiScale, settings.windowAlpha = 1.0, 1.0
	settings.guideScale, settings.guideAlpha = 1.0, 1.0
	settings.guideWindowSize, settings.guideWindowSizes, settings.miniPanelSize = nil, nil, nil
	settings.windowPositions.guideWindow = nil
	settings.listSplit = ns.Defaults.settings.listSplit
	settings.minimapIcon = { hide = false, angle = ns.Defaults.settings.minimapIcon.angle }
end
