local ns = WorthPreparing

-- /wprep debug: a plain-text report of everything useful for working out what went wrong,
-- plus a short log of recent internal events. Nothing here is sent anywhere.
local D = {}
ns.Debug = D

local LOG_SIZE = 80
local log = {}

function D.Log(category, message)
	log[#log + 1] = { at = GetTime and GetTime() or 0, clock = date and date("%H:%M:%S") or "", category = category, message = tostring(message) }
	if #log > LOG_SIZE then
		table.remove(log, 1)
	end
end

local function line(out, ...)
	local parts = {}
	for i = 1, select("#", ...) do
		parts[#parts + 1] = tostring((select(i, ...)))
	end
	out[#out + 1] = table.concat(parts, "")
end

local function section(out, title)
	out[#out + 1] = ""
	out[#out + 1] = "== " .. title .. " =="
end

local function spotText(spot)
	if not spot then
		return "no spot"
	end
	return string.format("map %s %.3f,%.3f%s", tostring(spot.mapID), spot.x or 0, spot.y or 0, spot.label and (" (" .. spot.label .. ")") or "")
end

local function safe(fn, ...)
	local ok, a, b, c, d, e = pcall(fn, ...)
	if ok then
		return a, b, c, d, e
	end
end

local function header(out)
	line(out, "Worth Preparing debug report, ", date and date("%Y-%m-%d %H:%M:%S") or "")
	local version, build = safe(GetBuildInfo)
	line(out, "Worth Preparing ", ns.GetAddonVersion(), "  |  DungeonJournal ", ns.Journal.Version() or "not loaded",
		"  |  client ", tostring(version), " (", tostring(build), ")  |  ", GetLocale and GetLocale() or "?")
	local _, class = UnitClass("player")
	local _, race = UnitRace("player")
	line(out, "Character: level ", ns.PlayerLevel(), " ", tostring(race), " ", tostring(class), ", ", tostring(UnitFactionGroup("player")))
	local s = ns.GetSettings()
	line(out, "Settings: theme ", s.theme, ", waypoints ", s.waypoints, ", share party ", tostring(s.shareParty),
		", count class quests ", tostring(s.countClassQuests), ", list filter ", s.listFilter,
		", hide finished ", tostring(s.hideFinished), ", hide no quests ", tostring(s.hideNoQuests))
	local hidden = {}
	for name in pairs(ns.HiddenDungeons()) do
		hidden[#hidden + 1] = name
	end
	table.sort(hidden)
	line(out, "Hidden dungeons (this character): ", #hidden > 0 and table.concat(hidden, ", ") or "none")
	local shownAgain = {}
	local entry = ns.db.dungeonHiding and ns.db.dungeonHiding[ns.Characters.CurrentKey() or ""]
	for name in pairs(entry and entry.shown or {}) do
		shownAgain[#shownAgain + 1] = name
	end
	table.sort(shownAgain)
	line(out, "Shown again by hand: ", #shownAgain > 0 and table.concat(shownAgain, ", ") or "none")
	local spf = _G.ShortestPathForever
	line(out, "Navigation: Shortest Path Forever ", (type(spf) == "table" and type(spf.API) == "table") and ("API v" .. tostring(spf.API.version) .. "." .. tostring(spf.API.minor)) or "no",
		", TomTom ", type(_G.TomTom) == "table" and "yes" or "no")
	local plugins = {}
	for _, tab in ipairs(ns.pluginTabs or {}) do
		plugins[#plugins + 1] = (tab.addon or tab.id) .. " " .. tostring(tab.version or "?") .. (tab.broken and " (errored)" or "")
	end
	line(out, "Add-on tabs: ", #plugins > 0 and table.concat(plugins, ", ") or "none")
	local starts = {}
	for _, entry in ipairs(ns.startOvers or {}) do
		starts[#starts + 1] = entry.id
	end
	line(out, "Start over: ", #starts > 0 and table.concat(starts, ", ") or "nobody registered",
		", Mini Panel pieces ", ns.MiniPanel.Off() and "turned off" or "on")
end

local function dungeonSection(out)
	local dungeon = ns.SelectedDungeon and ns.SelectedDungeon()
	section(out, "Open dungeon")
	if not dungeon then
		line(out, "none")
		return
	end
	local viewing = ns.ViewingCharacter and ns.ViewingCharacter()
	local result = ns.Readiness.Evaluate(dungeon, viewing)
	local _, long = ns.Readiness.Describe(result)
	line(out, dungeon.name, " (", dungeon.levelText or "?", ")", viewing and (" viewed as " .. tostring(viewing.name)) or "", ": ", long)
	for _, row in ipairs(result.rows) do
		line(out, "  [", row.state, "] ", row.quest.id, " ", row.name, row.step and (" step " .. tostring(row.step.id)) or "",
			row.chain and (" chain " .. row.chain.beforeDone .. "/" .. row.chain.before .. (row.chain.after and " +after" or "")) or "",
			" | ", row.text or "", " | ", spotText(row.target))
	end
	for _, u in ipairs(result.unavailable or {}) do
		line(out, "  [not for you] ", u.quest.id, " ", u.quest.name, " | ", u.reason)
	end
	local okInstance, name, instanceType, _, _, _, _, _, instanceID = pcall(GetInstanceInfo)
	local matches = {}
	for _, d in ipairs((ns.Journal.DungeonsForInstance())) do
		matches[#matches + 1] = d.name
	end
	line(out, "Instance: ", okInstance and (tostring(name) .. " / " .. tostring(instanceType) .. " / " .. tostring(instanceID)) or "?",
		"  matches: ", #matches > 0 and table.concat(matches, ", ") or "none")
	if #matches > 1 then
		line(out, "DungeonJournal location: ", tostring(ns.Journal.DescribeLocation()))
	end
end

local function questLogSection(out)
	section(out, "Quest log")
	if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then
		line(out, "quest log API missing")
		return
	end
	for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
		local info = safe(C_QuestLog.GetInfo, i)
		if type(info) == "table" and not info.isHeader and info.questID then
			local objectives = {}
			for _, o in ipairs(safe(C_QuestLog.GetQuestObjectives, info.questID) or {}) do
				objectives[#objectives + 1] = tostring(o.text) .. (o.finished and " (done)" or "")
			end
			line(out, "  ", info.questID, " ", tostring(info.title), ns.Journal.Finished(info.questID) and " [finished]" or "",
				#objectives > 0 and (" | " .. table.concat(objectives, "; ")) or "")
		end
	end
end

local function charactersSection(out)
	section(out, "Saved characters")
	for _, snap in ipairs(ns.Characters.List(true)) do
		local done, inLog = 0, 0
		for _ in pairs(snap.completed or {}) do
			done = done + 1
		end
		for _ in pairs(snap.log or {}) do
			inLog = inLog + 1
		end
		line(out, "  ", snap.name, snap.surname and (" " .. snap.surname) or "", ", level ", tostring(snap.level), " ", tostring(snap.class),
			", ", done, " quests done, ", inLog, " in log, updated ", ns.RelativeTime(snap.updated),
			snap.guid and "" or " (no GUID key)", ns.Characters.IsCurrent(snap.key) and "  <- playing" or "",
			snap.demo and " (demo)" or "")
	end
end

local function guideSection(out)
	section(out, "Guide")
	if ns.MiniPanelState and #(ns.guidePanels or {}) > 0 then
		local pieces, state = ns.MiniPanelState()
		line(out, "Mini Panel pieces: ", pieces)
		line(out, "Mini Panel: ", state, ns.GuideWindowState and (", " .. ns.GuideWindowState()) or "")
	end
	local active = ns.Guide.Active()
	if not active then
		line(out, "off", ns.Guide.Saved() and (" (saved for this character: " .. ns.Guide.Saved() .. ", resumes after login)") or "")
		return
	end
	local plan = ns.Guide.Plan()
	local _, backend = ns.Waypoints.Current()
	if ns.GuideWindowState then
		line(out, "Guide window: ", ns.GuideWindowState())
	end
	line(out, active, ns.Guide.Paused() and (" (paused, inside " .. ns.Guide.PausedIn() .. ")") or "", ", via ", tostring(backend),
		plan and (", " .. #plan.stops .. " stops, " .. (plan.refined and "travel times" or "straight lines") .. ", about " .. math.floor((plan.total or 0) / 60) .. " min") or "")
	for i, stop in ipairs(plan and plan.stops or {}) do
		line(out, "  ", i, ". ", stop.title, " | ", spotText(stop.spot), " | ", stop.key)
	end
end

local function partySection(out)
	local P = ns.Party
	section(out, "Party")
	line(out, "In group: ", tostring(P.InGroup()), ", raid: ", tostring(P.InRaid()), P.DemoKind() and (" (demo " .. P.DemoKind() .. ")") or "",
		", sharing: ", tostring(ns.GetSettings().shareParty))
	for _, u in ipairs(P.GroupUnits()) do
		line(out, "  unit ", tostring(u.unit), " ", tostring(u.name), u.surname and (" " .. u.surname) or "", ", ",
			u.online and "online" or "OFFLINE", ", group ", tostring(u.subgroup), u.guid and "" or ", GUID hidden")
	end
	for _, m in ipairs(P.DebugMembers()) do
		local done, inLog = 0, 0
		for _ in pairs(m.snapshot and m.snapshot.completed or {}) do
			done = done + 1
		end
		for _ in pairs(m.snapshot and m.snapshot.log or {}) do
			inLog = inLog + 1
		end
		line(out, "  member ", tostring(m.name), " session ", tostring(m.session), ", seq ", tostring(m.seq), ", level ",
			tostring(m.snapshot and m.snapshot.level), ", ", done, " done, ", inLog, " in log, FDJ ", tostring(m.fdj),
			", heard ", m.at and string.format("%.0fs ago", GetTime() - m.at) or "never", m.profile and (", demo " .. m.profile) or "")
		local hid = {}
		for name in pairs(m.snapshot and m.snapshot.hidden or {}) do
			hid[#hid + 1] = name
		end
		if #hid > 0 then
			table.sort(hid)
			line(out, "    hid: ", table.concat(hid, ", "))
		end
	end
	local status = P.ShareStatus()
	if status then
		line(out, "Sharing ", status.index, " of ", status.total, ": ", tostring(status.name), status.manual and " (waiting for a click)" or "",
			#status.waiting > 0 and (", waiting on " .. table.concat(status.waiting, ", ")) or "")
	end
	section(out, "WorthComms")
	local lib = _G.WorthComms
	if type(lib) ~= "table" then
		line(out, "not loaded")
		return
	end
	local lockdown = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
	line(out, "v", tostring(lib.version), ", session ", tostring(lib.session), ", queued ", #(lib.queue or {}), ", allowance ",
		tostring(lib.tokens), ", lockdown ", tostring(lockdown))
	local now = GetTime()
	for _, h in ipairs(lib.History and lib.History() or {}) do
		line(out, string.format("  %5.0fs ago %-10s %s %s %s bytes in %s part(s), %s %s", now - (h.at or now), h.dir or "?",
			tostring(h.module or ""), tostring(h.kind or ""), tostring(h.bytes or ""), tostring(h.parts or ""),
			tostring(h.channel or ""), h.who and ("<" .. tostring(h.who) .. ">") or ""))
	end
end

-- each add-on's own lines (UI/API.lua RegisterTab's debug)
local function pluginSections(out)
	for _, tab in ipairs(ns.pluginTabs or {}) do
		if type(tab.debug) == "function" then
			section(out, tab.addon or tab.label)
			local ok, text = pcall(tab.debug)
			line(out, ok and tostring(text or "") or ("(failed: " .. tostring(text) .. ")"))
		end
	end
end

local function logSection(out)
	section(out, "Recent events")
	for _, entry in ipairs(log) do
		line(out, "  ", entry.clock, " [", entry.category, "] ", entry.message)
	end
end

function D.Report()
	local out = {}
	for _, part in ipairs({ header, dungeonSection, questLogSection, charactersSection, guideSection, partySection, pluginSections, logSection }) do
		local ok, err = pcall(part, out)
		if not ok then
			line(out, "(this part failed: ", err, ")")
		end
	end
	return table.concat(out, "\n")
end
