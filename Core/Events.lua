local ns = WorthPreparing

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
frame:RegisterEvent("ZONE_CHANGED")
frame:RegisterEvent("ZONE_CHANGED_INDOORS")
frame:RegisterEvent("QUEST_LOG_UPDATE")
frame:RegisterEvent("QUEST_ACCEPTED")
frame:RegisterEvent("QUEST_TURNED_IN")
frame:RegisterEvent("QUEST_REMOVED")
frame:RegisterEvent("PLAYER_LEVEL_UP")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("UNIT_CONNECTION")
frame:RegisterEvent("BAG_UPDATE_DELAYED")

local lastInstance
local lastCarried
local lastWing
local wingTicker
ns.wingListeners = {} -- { id, fn }, from API.RegisterWingChanged

-- open the wing you're in once it's known; a dungeon picked by hand stays until the wing changes
local function followWing()
	local wing, inside = ns.Journal.SureWing()
	-- FDJ can learn the wing from what you fight, with no room change: recheck until it knows
	local waiting = inside and not wing
	if waiting and not wingTicker then
		wingTicker = C_Timer.NewTicker(3, function() pcall(followWing) end)
	elseif not waiting and wingTicker then
		wingTicker:Cancel()
		wingTicker = nil
	end
	if wing == lastWing then
		return
	end
	lastWing = wing
	if not wing then
		return
	end
	if ns.selectedDungeon ~= wing then
		ns.Debug.Log("wing", "in " .. wing .. ", opened it")
		ns.SelectDungeon(wing)
	end
	for _, entry in ipairs(ns.wingListeners) do
		local ok, err = pcall(entry.fn, wing)
		if not ok then
			ns.Debug.Log("wing", entry.id .. " failed: " .. tostring(err))
		end
	end
end

function ns.PrintVerdict(dungeon)
	local result = ns.Readiness.Evaluate(dungeon)
	local _, long, color = ns.Readiness.Describe(result)
	ns.Print(dungeon.name .. ": " .. ns.ColorText(long, color))
	if result.verdict == "missing" or result.verdict == "low" then
		for _, row in ipairs(result.rows) do
			if row.state == "missing" then
				ns.Print("  " .. ns.ColorText(row.name, ns.COLORS.missing) .. ": " .. row.text)
			elseif row.state == "low" and result.need > 0 then
				ns.Print("  " .. ns.ColorText(row.name, ns.COLORS.locked) .. ": " .. row.text)
			end
		end
	end
end

local function shortName(name)
	return (name:gsub("^Scarlet Monastery: ", "SM "):gsub("^Dire Maul: ", "DM "):gsub("^Stratholme: ", "Strat "):gsub("^The ", ""))
end

-- /wprep check: the dungeon you're in, else one line for every dungeon at your level
function ns.PrintSummary()
	local inside = ns.Journal.DungeonsForInstance()
	if inside[1] then
		for _, dungeon in ipairs(inside) do
			ns.PrintVerdict(dungeon)
		end
		return
	end
	local list = ns.Readiness.AtYourLevel()
	if #list == 0 then
		ns.Print("Nothing to prepare for at your level right now.")
		return
	end
	local parts = {}
	for _, item in ipairs(list) do
		local short, _, color = ns.Readiness.Describe(item.result)
		parts[#parts + 1] = shortName(item.dungeon.name) .. ": " .. ns.ColorText(short, color)
	end
	ns.Print(table.concat(parts, "  \194\183  "))
	for _, item in ipairs(list) do
		local v = item.result.verdict
		if v == "missing" or v == "low" then
			local names = {}
			for _, row in ipairs(item.result.rows) do
				if row.state == (v == "missing" and "missing" or "low") then
					names[#names + 1] = row.name .. (v == "low" and row.requires and (" (level " .. row.requires .. ")") or "")
				end
			end
			ns.Print("  " .. shortName(item.dungeon.name) .. (v == "missing" and " needs: " or " waits on: ")
				.. ns.ColorText(table.concat(names, ", "), v == "missing" and ns.COLORS.missing or ns.COLORS.locked))
		end
	end
	ns.Print("For one dungeon's details: /wprep check <name>, e.g. /wprep check bfd")
end

local function announceInstance()
	local matches, name = ns.Journal.DungeonsForInstance()
	if not name or not matches[1] then
		lastInstance = nil
		return
	end
	local _, _, _, _, _, _, _, instanceID = GetInstanceInfo()
	local key = tostring(instanceID or name)
	if key == lastInstance then
		return
	end
	lastInstance = key
	if not ns.GetSettings().announceOnEnter then
		return
	end
	for _, dungeon in ipairs(matches) do
		local result = not ns.IsDungeonHidden(dungeon.name) and ns.Readiness.Evaluate(dungeon)
		if result and (result.verdict == "missing" or result.verdict == "ready" or (result.verdict == "low" and result.need > 0)) then
			ns.PrintVerdict(dungeon)
		end
	end
end

frame:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 == ns.name then
			ns.InitDatabase()
			ns.Skin.Request(ns.GetSettings().theme, ns.GetSettings().font)
		end
		return
	end

	if event == "PLAYER_LOGIN" then
		C_Timer.After(5, function() pcall(ns.Characters.UpdateAtLogin) end)
		local ok, err = pcall(ns.EnsureMinimapButton)
		if not ok then
			ns.Print("Minimap button failed to load: " .. tostring(err))
		end
		if not ns.Journal.Available() then
			ns.Print("ForeverDungeonJournal isn't loaded, so there's no quest data to check.")
		end
		local version = ns.GetAddonVersion()
		local lastSeen = ns.GetLastSeenVersion()
		-- add-ons that contribute patch notes: an update opens them too; one that's new offers its own tour
		-- to people who'd already had their Worth Preparing tour
		local addonUpdated = false
		ns.PluginUpdatedFrom, ns.PendingIntros = {}, {}
		local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
		for _, spec in ipairs(ns.pluginChangelogs or {}) do
			local current = meta and spec.addon and meta(spec.addon, "Version")
			local seen = ns.PluginSeenVersion(spec.id)
			if current and seen == nil then
				if ns.WasTourOffered() and ns.pluginIntros[spec.id] then
					ns.PendingIntros[#ns.PendingIntros + 1] = { id = ns.pluginIntros[spec.id], addon = spec.addon }
				end
			elseif current and seen ~= current then
				ns.PluginUpdatedFrom[spec.id] = seen
				addonUpdated = true
			end
			if current then
				ns.SetPluginSeenVersion(spec.id, current)
			end
		end
		if addonUpdated and version == lastSeen and ns.GetSettings().showPatchNotesOnUpdate then
			C_Timer.After(1, function() pcall(ns.SelectAboutTab) end)
		end
		if version and version ~= lastSeen then
			ns.UpdatedFromVersion = lastSeen
			ns.SetLastSeenVersion(version)
			if lastSeen and ns.GetSettings().showPatchNotesOnUpdate then
				C_Timer.After(1, function()
					local shown, showErr = pcall(ns.SelectAboutTab)
					if not shown then
						ns.Print("Patch notes failed to open: " .. tostring(showErr))
					end
				end)
			end
		end
		return
	end

	if event == "BAG_UPDATE_DELAYED" then
		-- a looted item can tick off a guide stop before the quest log notices, or an item to grab on the way
		local carried = ns.Journal.CarriedSignature(ns.Journal.CarriedItems())
		local changedItems = carried ~= lastCarried
		lastCarried = carried
		if changedItems then
			ns.Characters.UpdateSoon()
			ns.Party.QuestsChanged()
		end
		if ns.Journal.RouteItemsInLog() or changedItems then
			ns.Readiness.Invalidate()
			ns.RefreshAll()
		end
		ns.UpdateGuideSoon()
		return
	end

	if event == "GROUP_ROSTER_UPDATE" or event == "UNIT_CONNECTION" then
		pcall(ns.Party.GroupChanged)
		ns.RefreshAll()
		return
	end

	if event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
		pcall(followWing)
		return
	end

	if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
		if event == "PLAYER_ENTERING_WORLD" then
			C_Timer.After(2, function() pcall(ns.Party.GroupChanged) end)
		end
		C_Timer.After(3, function()
			pcall(followWing)
			local ok, err = pcall(announceInstance)
			if not ok then
				ns.Print("Dungeon check failed: " .. tostring(err))
			end
			ns.UpdateGuideSoon()
		end)
		return
	end

	ns.Readiness.Invalidate()
	ns.Characters.UpdateSoon()
	ns.Party.QuestsChanged()
	ns.UpdateGuideSoon()
	ns.RefreshAll()
end)

local guidePending = false

-- coalesced: QUEST_LOG_UPDATE fires in bursts
function ns.UpdateGuideSoon()
	if guidePending or not ns.Guide.Active() then
		return
	end
	guidePending = true
	C_Timer.After(0.5, function()
		guidePending = false
		local ok, err = pcall(ns.Guide.Update)
		if not ok then
			ns.Print("Guide failed: " .. tostring(err))
		end
	end)
end
