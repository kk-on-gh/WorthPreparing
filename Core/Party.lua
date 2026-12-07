local ns = WorthPreparing
local J = ns.Journal
local Comms = WorthComms

-- Group members' dungeon quests over WorthComms, module "WP". Sending is opt-in (shareParty);
-- whatever arrives from members who share is shown either way.
--   F  full snapshot: to the group when you join or start sharing, whispered back to whoever asks
--   D  changes since the last message, with a sequence number; a gap asks for a full one again
--   Q  "please whisper me your snapshot": sent when you join a group (or reload in one)
--   O  stopped sharing
--   R  share request, whispered to one member; A their answer (see Share requests below)
-- F and D end with fields 0.1 clients don't read: "R" (handles requests) and which logged quests
-- the game lets them share. 0.4 adds the dungeons you hid: F's last field, and D's as "H<names>" only when they changed.
-- 0.5.1 adds what you carry of the items quests need in the bags: "I<counts>", after those, D's only when it changed.
-- A member without it has items = nil: not known, never taken as empty bags.
-- Members are evaluated with the same rules as the Roster, against this client's quest data.
local P = {}
ns.Party = P

local MODULE = "WP"
local VERSION = "1"
local CHANGE_DELAY = 0.4

local members = {} -- session -> { session, sender, guid, name, surname, snapshot, seq, at, canAsk }
local asks, requests = {}, {} -- share requests we sent (by member session), and ones sent to us
local demo -- /wprep demo party|raid: pretend group members, this session only
local sent -- what the group last heard from us: { seq, level, completed = set, log = map }
local wasGrouped = false

local function sharing()
	return ns.GetSettings().shareParty == true
end

-- sorted ids as base-36 gaps: "1a,3,2f"
local function encodeIDs(set, mark)
	local ids = {}
	for id in pairs(set) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	local out, last = {}, 0
	for i, id in ipairs(ids) do
		out[i] = string.format("%x", id - last) .. ((mark and mark(id)) and "!" or "")
		last = id
	end
	return table.concat(out, ",")
end

local function decodeIDs(text, withMark)
	local set, last = {}, 0
	for part in tostring(text or ""):gmatch("[^,]+") do
		local digits, bang = part:match("^(%x+)(!?)$")
		if digits then
			last = last + tonumber(digits, 16)
			if withMark then
				set[last] = bang == "!"
			else
				set[last] = true
			end
		end
	end
	return set
end

-- the dungeons you hid, sorted page names: "Maraudon,The Stockade"
local function hiddenNames()
	local names = {}
	for name in pairs(ns.HiddenDungeons()) do
		names[#names + 1] = (name:gsub(",", ""))
	end
	table.sort(names)
	return table.concat(names, ",")
end

-- { [itemID] = count } as base-36 gaps, "x<count>" when more than one: "1a,3x4"
local function encodeCounts(items)
	local ids = {}
	for id in pairs(items or {}) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	local out, last = {}, 0
	for i, id in ipairs(ids) do
		local n = items[id]
		out[i] = string.format("%x", id - last) .. (n > 1 and string.format("x%x", n) or "")
		last = id
	end
	return "I" .. table.concat(out, ",")
end

local function decodeCounts(text)
	if type(text) ~= "string" or text:sub(1, 1) ~= "I" then
		return nil
	end
	local items, last = {}, 0
	for part in text:sub(2):gmatch("[^,]+") do
		local gap, n = part:match("^(%x+)x?(%x*)$")
		if gap then
			last = last + tonumber(gap, 16)
			items[last] = n ~= "" and tonumber(n, 16) or 1
		end
	end
	return items
end

local function decodeNames(text)
	local set = {}
	for name in tostring(text or ""):gmatch("[^,]+") do
		set[name] = true
	end
	return set
end

local function field(value)
	return (tostring(value or ""):gsub("[;\t]", ""))
end

local function snapshotFrom(m, info)
	return {
		key = "party:" .. (m.guid ~= "" and m.guid or m.session), guid = m.guid, name = m.name, surname = m.surname,
		class = info.class, race = info.race, raceName = info.raceName, faction = info.faction,
		level = tonumber(info.level) or 1, updated = time(), completed = info.completed, log = info.log, items = info.items,
		shareable = info.shareable or {}, hidden = info.hidden or {}, party = true,
	}
end

local function changed()
	ns.Readiness.Invalidate()
	ns.RefreshAll()
end

-- Sending

-- the ones the game lets you share; only meaningful for your own log
local function shareableOf(ids)
	local set = {}
	for id in pairs(ids) do
		if J.IsShareable(id) then
			set[id] = true
		end
	end
	return set
end

local function fullPayload(live)
	local fields = {
		VERSION, live.guid or "", live.name, live.surname or "", live.class, live.race, live.raceName or "",
		live.faction, live.level, J.Version() or "", sent.seq,
		encodeIDs(live.completed), encodeIDs(live.log, function(id) return live.log[id] end),
		"R", encodeIDs(shareableOf(live.log)), hiddenNames(), encodeCounts(live.items),
	}
	for i, value in ipairs(fields) do
		fields[i] = field(value)
	end
	return table.concat(fields, ";")
end

local function remember(live, seq)
	local log = {}
	for id, finished in pairs(live.log) do
		log[id] = finished
	end
	local completed = {}
	for id in pairs(live.completed) do
		completed[id] = true
	end
	sent = { seq = seq, level = live.level, completed = completed, log = log, hidden = hiddenNames(), items = encodeCounts(live.items) }
end

-- an empty read right after login (quest data not loaded yet) would tell the group you've done
-- nothing: wait for it, a few tries, before believing it
local function readLive(tries)
	local live = ns.Characters.ReadLive()
	if next(live.completed) or (tries or 0) >= 3 then
		return live
	end
	local known = ns.Characters.Get(live.key)
	if (sent and next(sent.completed)) or (known and type(known.completed) == "table" and next(known.completed)) then
		return nil
	end
	return live
end

local function sendFull(distribution, target, tries)
	if not sharing() then
		return
	end
	local live = readLive(tries)
	if not live then
		C_Timer.After(5, function() pcall(sendFull, distribution, target, (tries or 0) + 1) end)
		return
	end
	if not sent then
		remember(live, 0)
	end
	Comms.Send(MODULE, "F", fullPayload(live), distribution, target)
	ns.Debug.Log("party", "sent full snapshot" .. (target and (" to " .. target) or " to the group"))
end

-- only what changed since the group last heard from us
local function sendChanges()
	if not (sharing() and Comms.InGroup()) then
		return
	end
	local live = readLive()
	if not live then
		return
	end
	if not sent then
		remember(live, 0)
		Comms.Send(MODULE, "F", fullPayload(live))
		return
	end
	local added, removed, logSet, logGone = {}, {}, {}, {}
	local hidden = hiddenNames()
	local hiddenChanged = hidden ~= sent.hidden
	local items = encodeCounts(live.items)
	local itemsChanged = items ~= sent.items
	local any = live.level ~= sent.level or hiddenChanged or itemsChanged
	for id in pairs(live.completed) do
		if not sent.completed[id] then
			added[id], any = true, true
		end
	end
	for id in pairs(sent.completed) do
		if not live.completed[id] then
			removed[id], any = true, true
		end
	end
	for id, finished in pairs(live.log) do
		if sent.log[id] ~= finished then
			logSet[id], any = finished, true
		end
	end
	for id in pairs(sent.log) do
		if live.log[id] == nil then
			logGone[id], any = true, true
		end
	end
	if not any then
		return
	end
	local seq = sent.seq + 1
	remember(live, seq)
	Comms.Send(MODULE, "D", table.concat({
		VERSION, field(live.guid), seq, live.level, encodeIDs(added), encodeIDs(removed),
		encodeIDs(logSet, function(id) return logSet[id] end), encodeIDs(logGone), encodeIDs(shareableOf(logSet)),
		hiddenChanged and field("H" .. hidden) or "", itemsChanged and items or "",
	}, ";"))
end

local pending = false

-- quest events come in bursts: one message for the lot. Hiding a dungeon goes the same way.
function P.QuestsChanged()
	if pending or not (sharing() and Comms.InGroup()) then
		return
	end
	pending = true
	C_Timer.After(CHANGE_DELAY, function()
		pending = false
		pcall(sendChanges)
	end)
end

P.HiddenChanged = P.QuestsChanged

-- Receiving

local function memberFor(session, sender)
	local m = members[session]
	if not m then
		m = { session = session }
		members[session] = m
	end
	m.sender, m.at = sender, GetTime()
	return m
end

local handlers = {}

function handlers.F(payload, sender, session)
	local f = { strsplit(";", payload) }
	if f[1] ~= VERSION then
		return
	end
	local m = memberFor(session, sender)
	m.guid, m.name, m.surname = f[2] or "", f[3] or "?", f[4] ~= "" and f[4] or nil
	m.fdj, m.seq = f[10], tonumber(f[11]) or 0
	m.canAsk = (f[14] or ""):find("R", 1, true) ~= nil
	-- a reload starts a new session: drop the old one
	for other, old in pairs(members) do
		if other ~= session and m.guid ~= "" and old.guid == m.guid then
			members[other] = nil
		end
	end
	m.snapshot = snapshotFrom(m, {
		class = f[5], race = f[6], raceName = f[7], faction = f[8], level = f[9],
		completed = decodeIDs(f[12]), log = decodeIDs(f[13], true), shareable = decodeIDs(f[15]), hidden = decodeNames(f[16]),
		items = decodeCounts(f[17]),
	})
	ns.Debug.Log("party", "full snapshot from " .. tostring(m.name) .. " (seq " .. tostring(m.seq) .. ", FDJ " .. tostring(m.fdj) .. ")")
	changed()
end

function handlers.D(payload, sender, session)
	local f = { strsplit(";", payload) }
	if f[1] ~= VERSION then
		return
	end
	local m = members[session]
	local seq = tonumber(f[3])
	if not (m and m.snapshot and seq) or seq ~= m.seq + 1 then
		ns.Debug.Log("party", "changes from " .. tostring(sender) .. " out of order (got " .. tostring(seq) .. ", had "
			.. tostring(m and m.seq) .. "): asked again")
		Comms.Send(MODULE, "Q", VERSION, "WHISPER", sender)
		return
	end
	m.seq, m.at = seq, GetTime()
	local snap = m.snapshot
	snap.level = tonumber(f[4]) or snap.level
	for id in pairs(decodeIDs(f[5])) do
		snap.completed[id] = true
	end
	for id in pairs(decodeIDs(f[6])) do
		snap.completed[id] = nil
	end
	for id, finished in pairs(decodeIDs(f[7], true)) do
		snap.log[id] = finished
		if P.MemberTook then
			P.MemberTook(m, id)
		end
	end
	for id in pairs(decodeIDs(f[8])) do
		snap.log[id] = nil
		snap.shareable[id] = nil
	end
	for id in pairs(decodeIDs(f[9])) do
		snap.shareable[id] = true
	end
	if f[10] and f[10]:sub(1, 1) == "H" then
		snap.hidden = decodeNames(f[10]:sub(2))
	end
	snap.items = decodeCounts(f[11]) or snap.items
	snap.updated = time()
	changed()
end

function handlers.Q(_, sender)
	ns.Debug.Log("party", tostring(sender) .. " asked for snapshots" .. (sharing() and "" or " (not sharing, ignored)"))
	if not sharing() then
		return
	end
	-- spread the answers out in a big raid
	local delay = (IsInRaid and IsInRaid()) and (math.random() * 2) or 0
	C_Timer.After(delay, function()
		pcall(sendFull, "WHISPER", sender)
	end)
end

function handlers.O(_, _, session)
	if members[session] then
		members[session] = nil
		changed()
	end
end

Comms.Register(MODULE, function(payload, kind, sender, _, session)
	local handler = handlers[kind]
	if handler then
		handler(payload, sender, session)
	end
end)

-- Group changes

function P.InGroup()
	return demo ~= nil or Comms.InGroup()
end

function P.InRaid()
	if demo then
		return demo.raid
	end
	return IsInRaid and IsInRaid() or false
end

-- every group member right now: { unit, name, surname, guid?, subgroup, online }
-- (an offline member keeps their spot in the group)
function P.GroupUnits()
	if demo then
		return demo.units
	end
	local units = {}
	if not Comms.InGroup() then
		return units
	end
	local raid = IsInRaid and IsInRaid()
	local count = raid and GetNumGroupMembers() or (GetNumSubgroupMembers and GetNumSubgroupMembers() or 0)
	for i = 1, count do
		local unit = raid and ("raid" .. i) or ("party" .. i)
		if UnitExists(unit) and not UnitIsUnit(unit, "player") then
			local name, second = UnitName(unit)
			local ok, guid = pcall(UnitGUID, unit)
			if not ok or (issecretvalue and issecretvalue(guid)) then
				guid = nil
			end
			local subgroup = 1
			if raid and GetRaidRosterInfo then
				local _, _, group = GetRaidRosterInfo(i)
				subgroup = group or 1
			end
			local online = not UnitIsConnected or UnitIsConnected(unit) ~= false
			units[#units + 1] = { unit = unit, name = name, surname = second, guid = guid, subgroup = subgroup, online = online }
		end
	end
	return units
end

function P.MySubgroup()
	if demo then
		return 1
	end
	if not (IsInRaid and IsInRaid() and GetRaidRosterInfo) then
		return 1
	end
	for i = 1, GetNumGroupMembers() do
		if UnitIsUnit("raid" .. i, "player") then
			local _, _, group = GetRaidRosterInfo(i)
			return group or 1
		end
	end
	return 1
end

local function matches(m, u)
	if m.guid and m.guid ~= "" and u.guid then
		return m.guid == u.guid
	end
	return m.name == u.name and (m.surname == nil or u.surname == nil or u.surname == "" or m.surname == u.surname)
end

-- a member's first message can land before our roster knows them, so nobody is dropped on the
-- first mismatch: only after MISSING_GRACE seconds of not matching anyone online
local MISSING_GRACE, JOIN_RETRY = 20, 4

local function rejoinRetry()
	if not (Comms.InGroup() and wasGrouped) then
		return
	end
	local silent = P.Silent()
	if #silent > 0 then
		ns.Debug.Log("party", #silent .. " still silent " .. JOIN_RETRY .. " s after joining: asked again")
		Comms.Send(MODULE, "Q", VERSION)
		sent = nil
		sendFull()
	end
end

function P.GroupChanged()
	if demo then
		return
	end
	local grouped = Comms.InGroup()
	local now = GetTime()
	if not grouped then
		-- keep anyone heard from just now: their message may have beaten our roster update
		local dropped = false
		for session, m in pairs(members) do
			if not (m.at and now - m.at < 10) then
				members[session], dropped = nil, true
			end
		end
		if dropped then
			changed()
		end
		if wasGrouped then
			sent, wasGrouped = nil, false
			if P.ClearRequests then
				P.ClearRequests()
			end
		end
		return
	end
	if not wasGrouped then
		wasGrouped = true
		sent = nil
		Comms.Send(MODULE, "Q", VERSION)
		sendFull()
		-- the first messages in a brand new group can be lost: once more for anyone still silent
		C_Timer.After(JOIN_RETRY, function() pcall(rejoinRetry) end)
	end
	-- leavers, and anyone gone offline: they send a fresh snapshot when they log back in
	local units, dropped = P.GroupUnits(), false
	for session, m in pairs(members) do
		local still = false
		for _, u in ipairs(units) do
			if u.online and matches(m, u) then
				still = true
				break
			end
		end
		if still then
			m.missingSince = nil
		else
			m.missingSince = m.missingSince or now
			if now - m.missingSince > MISSING_GRACE then
				members[session], dropped = nil, true
			end
		end
	end
	if dropped then
		changed()
	end
end

function P.SetSharing(on)
	ns.GetSettings().shareParty = on and true or false
	if not Comms.InGroup() then
		return
	end
	if on then
		sent = nil
		sendFull()
	else
		Comms.Send(MODULE, "O", VERSION)
		sent = nil
	end
end

-- Reading

-- the group members who share, with their unit info: { member, unit }
function P.Members()
	local list = {}
	for _, u in ipairs(P.GroupUnits()) do
		for _, m in pairs(members) do
			if u.online and m.snapshot and matches(m, u) then
				list[#list + 1] = { member = m, unit = u }
				break
			end
		end
	end
	table.sort(list, function(a, b) return (a.member.name or "") < (b.member.name or "") end)
	return list
end

-- group members we've heard nothing from (online ones; P.Offline has the rest)
function P.Silent()
	local list = {}
	for _, u in ipairs(P.GroupUnits()) do
		local found = not u.online
		for _, m in pairs(members) do
			if m.snapshot and matches(m, u) then
				found = true
				break
			end
		end
		if not found then
			list[#list + 1] = u
		end
	end
	return list
end

function P.Offline()
	local list = {}
	for _, u in ipairs(P.GroupUnits()) do
		if not u.online then
			list[#list + 1] = u
		end
	end
	return list
end

function P.Name(m)
	if m.surname and ns.GetSettings().fullNames then
		return m.name .. " " .. m.surname
	end
	return m.name
end

-- Sharing quests
-- One quest at a time: share it, then wait until everyone who needs it has answered (accepted,
-- declined, already has it, ...), read from the game's own messages to the sharer and, for members
-- who share their quests, from the quest turning up in their log. "Busy" puts that person back in
-- the queue. Nobody answering moves on after a while, so nothing hangs.

local ANSWER_WAIT, RETRIES = 30, 2

-- the game's messages to whoever shares a quest, in the client's language
local ANSWERS = {
	{ "ERR_QUEST_PUSH_ACCEPTED_S", "accepted", "%s has accepted your quest." },
	{ "ERR_QUEST_PUSH_DECLINED_S", "declined", "%s has declined your quest." },
	{ "ERR_QUEST_PUSH_BUSY_S", "busy", "%s is busy." },
	{ "ERR_QUEST_PUSH_ONQUEST_S", "has", "%s is already on that quest." },
	{ "ERR_QUEST_PUSH_ALREADY_DONE_S", "done", "%s has completed that quest." },
	{ "ERR_QUEST_PUSH_INVALID_S", "invalid", "%s is not eligible for that quest." },
	{ "ERR_QUEST_PUSH_LOG_FULL_S", "full", "%s's quest log is full." },
	{ "ERR_QUEST_PUSH_TIMER_EXPIRED_S", "expired", "%s did not respond in time." },
	{ "ERR_QUEST_PUSH_NOT_IN_PARTY_S", "gone", "%s is not in your party." },
}

local patterns
local function answerPatterns()
	if patterns then
		return patterns
	end
	patterns = {}
	for _, entry in ipairs(ANSWERS) do
		local text = type(_G[entry[1]]) == "string" and _G[entry[1]] or entry[3]
		local pattern = "^" .. text:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1"):gsub("%%s", "(.+)") .. "$"
		patterns[#patterns + 1] = { pattern = pattern, answer = entry[2] }
	end
	return patterns
end

local queue = {} -- { id, name, targets = { { name, surname, guid } }, tries }
local current -- the item being shared: + waiting = { [target] = true }, started
local done, total = 0, 0
local manual = false -- the game refused a share that wasn't a click: one click per quest from then on
local lastShareAt = -100

local function key(name)
	return tostring(name or ""):lower():gsub("%-.*$", "")
end

local function matchTarget(target, who)
	who = key(who)
	return who == key(target.name) or (target.surname and who == key(target.name .. " " .. target.surname))
end

local shareNext

local function finish()
	lastShareAt = GetTime()
	current = nil
	done = done + 1
	ns.RefreshAll()
	if queue[1] and not manual then
		C_Timer.After(0.5, function() shareNext() end)
	elseif not queue[1] then
		ns.Print("Done sharing.")
		done, total = 0, 0
		ns.RefreshAll()
	end
end

local function answered(target, answer)
	if not (current and current.waiting[target]) then
		return
	end
	ns.Debug.Log("share", tostring(target.name) .. ": " .. tostring(answer) .. " (" .. tostring(current.name) .. ")")
	current.waiting[target] = nil
	if answer == "busy" and (current.tries or 0) < RETRIES then
		queue[#queue + 1] = { id = current.id, name = current.name, targets = { target }, tries = (current.tries or 0) + 1 }
		total = total + 1
	end
	if not next(current.waiting) then
		finish()
	end
end

function shareNext()
	local item = table.remove(queue, 1)
	if not item then
		return
	end
	current = item
	current.waiting, current.started = {}, GetTime()
	local names = {}
	for _, target in ipairs(item.targets) do
		current.waiting[target] = true
		names[#names + 1] = tostring(target.name)
	end
	ns.Debug.Log("share", "sharing " .. tostring(item.name) .. " (" .. tostring(item.id) .. ") with " .. table.concat(names, ", ")
		.. ((item.tries or 0) > 0 and (", retry " .. item.tries) or ""))
	if demo then
		-- pretend members answer after a moment, as real ones would
		local answers = { "accepted", "accepted", "accepted", "busy", "declined" }
		for _, target in ipairs(item.targets) do
			C_Timer.After(1 + math.random() * 2, function()
				answered(target, answers[math.random(#answers)])
			end)
		end
		ns.Print("(demo) Sharing " .. tostring(item.name) .. ".")
	else
		J.ShareQuest(item.id)
	end
	ns.RefreshAll()
	local mine = current
	local function check()
		if current ~= mine then
			return
		end
		if GetTime() - mine.started >= ANSWER_WAIT then
			local silent = {}
			for target in pairs(mine.waiting) do
				silent[#silent + 1] = tostring(target.name)
			end
			ns.Debug.Log("share", "no answer in " .. ANSWER_WAIT .. " s from " .. table.concat(silent, ", ") .. " (" .. tostring(mine.name) .. "), moving on")
			finish()
		else
			C_Timer.After(1, check)
		end
	end
	C_Timer.After(1, check)
end

-- items: { { id, name, targets = { { name, surname, guid } } } }; targets are the members who need it
function P.ShareQuests(items)
	if #items == 0 then
		return
	end
	local idle = current == nil and not queue[1]
	if idle then
		done, total = 0, 0
	end
	for _, item in ipairs(items) do
		queue[#queue + 1] = item
	end
	total = total + #items
	if idle then
		manual = false
		ns.Print("Sharing " .. #items .. (#items == 1 and " quest" or " quests") .. " with your group, one at a time as each is answered.")
		shareNext()
	end
end

-- after the game refused a share from the queue: the next one, from a click
function P.ShareNext()
	if not current and queue[1] then
		shareNext()
	end
end

function P.StopSharing()
	queue, current, done, total = {}, nil, 0, 0
	ns.RefreshAll()
end

-- { index, total, name, waiting = { names }, manual } while sharing, else nil
function P.ShareStatus()
	if not current and not queue[1] then
		return nil
	end
	local item = current or queue[1]
	local names = {}
	for target in pairs(current and current.waiting or {}) do
		names[#names + 1] = target.name
	end
	table.sort(names)
	return { index = done + 1, total = total, name = item.name, waiting = names, manual = manual and not current }
end

local shareEvents = CreateFrame("Frame")
shareEvents:RegisterEvent("CHAT_MSG_SYSTEM")
shareEvents:RegisterEvent("ADDON_ACTION_BLOCKED")
shareEvents:RegisterEvent("ADDON_ACTION_FORBIDDEN")
shareEvents:SetScript("OnEvent", function(_, event, a1, a2)
	if event == "CHAT_MSG_SYSTEM" then
		if type(a1) ~= "string" or (issecretvalue and issecretvalue(a1)) then
			return
		end
		-- word for word while sharing, to check the game's answers against ANSWERS
		if current or GetTime() - lastShareAt < 5 then
			ns.Debug.Log("system", a1)
		end
		if not current then
			return
		end
		for _, p in ipairs(answerPatterns()) do
			local who = a1:match(p.pattern)
			if who then
				for target in pairs(current.waiting) do
					if matchTarget(target, who) then
						answered(target, p.answer)
						return
					end
				end
				ns.Debug.Log("share", tostring(who) .. ": " .. p.answer .. ", not someone we were waiting on")
				return
			end
		end
	elseif (a1 == ns.name or a1 == "ForeverDungeonJournal") and current and GetTime() - current.started < 2 then
		-- the share didn't go out: put it back, and wait for a click
		manual = true
		table.insert(queue, 1, { id = current.id, name = current.name, targets = current.targets, tries = current.tries })
		current = nil
		ns.Print("The game only lets a quest be shared from a click. Use Share next for each of the rest.")
		ns.Debug.Log("share", "blocked: " .. tostring(a1) .. " " .. tostring(a2))
		ns.RefreshAll()
	end
end)

-- a member who shares their quests took it: that's an answer too
function P.MemberTook(m, id)
	if not current or current.id ~= id then
		return
	end
	for target in pairs(current.waiting) do
		if (target.guid and target.guid ~= "" and target.guid == m.guid) or matchTarget(target, m.name) then
			answered(target, "accepted")
			return
		end
	end
end

-- Share requests
-- Ask the member holding the most quests you're missing (the exact step you need, and only ones the
-- game lets them share) to share them with you. R is whispered to them alone. Their client holds it
-- until they're out of combat, out of instances and not sharing anything else, shows a small popup,
-- and answers with A: H held, W on screen, S sharing, X no (with a reason).

local ASK_REPLY_WAIT, ASK_COOLDOWN, ASK_SHARING_WAIT, HELD_MAX, POPUP_SECONDS = 15, 60, 90, 25 * 60, 60
local ASK_STATES = { H = "held", W = "shown", S = "sharing", X = "no" }
local showing -- the request on screen
local demoAnswer -- set by the demo below

local function shortName(sender)
	return (tostring(sender or ""):gsub("%-.*$", ""))
end

local function askActive(a)
	return a ~= nil and a.state ~= "no"
end

local function sweepAsks()
	local now, any = GetTime(), false
	for session, a in pairs(asks) do
		local age = now - a.at
		if not members[session] then
			asks[session], any = nil, true
		elseif a.state == "sent" and age > ASK_REPLY_WAIT then
			a.state, a.at, a.reason, any = "no", now, "didn't answer", true
		elseif (a.state == "sharing" and age > ASK_SHARING_WAIT) or (a.state == "no" and age > ASK_COOLDOWN)
			or ((a.state == "held" or a.state == "shown") and age > HELD_MAX) then
			asks[session], any = nil, true
		end
	end
	return any
end

-- who to ask in a dungeon, from your own rows: { { member, ids } }, most quests first.
-- Leaves out quests an open request already covers, and anyone asked in the last minute.
function P.AskCandidates(rows)
	sweepAsks()
	local covered = {}
	for _, a in pairs(asks) do
		if askActive(a) then
			for id in pairs(a.ids) do
				covered[id] = true
			end
		end
	end
	local need = {}
	for _, row in ipairs(rows or {}) do
		if row.state == "missing" or row.state == "inside" then
			local id = row.step and row.step.id or row.quest.id
			if not J.InLog(id) and not covered[id] then
				need[#need + 1] = id
			end
		end
	end
	local list = {}
	if #need == 0 then
		return list
	end
	for _, entry in ipairs(P.Members()) do
		local m = entry.member
		local snap = m.snapshot
		if m.canAsk and not asks[m.session] then
			local ids = {}
			for _, id in ipairs(need) do
				if snap.log[id] ~= nil and snap.shareable and snap.shareable[id] then
					ids[#ids + 1] = id
				end
			end
			if #ids > 0 then
				list[#list + 1] = { member = m, ids = ids }
			end
		end
	end
	table.sort(list, function(a, b)
		if #a.ids ~= #b.ids then
			return #a.ids > #b.ids
		end
		return (a.member.name or "") < (b.member.name or "")
	end)
	return list
end

function P.Ask(candidate, dungeonName)
	local m = candidate.member
	local set = {}
	for _, id in ipairs(candidate.ids) do
		set[id] = true
	end
	asks[m.session] = { state = "sent", at = GetTime(), ids = set, name = P.Name(m) }
	ns.Debug.Log("ask", "asked " .. tostring(m.name) .. " for " .. table.concat(candidate.ids, ", ") .. " (" .. tostring(dungeonName) .. ")")
	if demo then
		demoAnswer(m.session)
	else
		Comms.Send(MODULE, "R", table.concat({ VERSION, encodeIDs(set), field(dungeonName) }, ";"), "WHISPER", m.sender)
	end
	ns.RefreshAll()
end

local ASK_TEXT = {
	sent = "Asked %s, waiting for an answer",
	held = "%s will see your request once they're out of combat and out of the dungeon",
	shown = "%s is looking at your request",
	sharing = "%s is sharing them with you",
}

-- one line about your latest request, or nil
function P.AskStatus()
	sweepAsks()
	local latest
	for _, a in pairs(asks) do
		if not latest or a.at > latest.at then
			latest = a
		end
	end
	if not latest then
		return nil
	end
	if latest.state == "no" then
		return latest.name .. ": " .. (latest.reason or "not now")
	end
	return ASK_TEXT[latest.state]:format(latest.name)
end

function handlers.A(payload, _, session)
	local f = { strsplit(";", payload) }
	local a = asks[session]
	local state = ASK_STATES[f[2] or ""]
	if f[1] ~= VERSION or not a or not state then
		return
	end
	a.state, a.at, a.reason = state, GetTime(), (f[3] or "") ~= "" and f[3] or nil
	ns.Debug.Log("ask", tostring(a.name) .. ": " .. state .. (a.reason and (", " .. a.reason) or ""))
	ns.RefreshAll()
end

-- Requests to us

local function reply(req, code, reason)
	ns.Debug.Log("ask", "answered " .. tostring(req.who) .. ": " .. code .. (reason and (", " .. reason) or ""))
	if not req.demo then
		Comms.Send(MODULE, "A", table.concat({ VERSION, code, field(reason) }, ";"), "WHISPER", req.from)
	end
end

-- what's still worth sharing: in your log, shareable, and not already theirs
local function requestItems(req)
	if req.preview then
		return req.preview
	end
	local m = members[req.session]
	local snap = m and m.snapshot
	local ids = {}
	for id in pairs(req.ids) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	local items = {}
	for _, id in ipairs(ids) do
		if J.InLog(id) and J.IsShareable(id) and not (snap and (snap.log[id] ~= nil or snap.completed[id])) then
			items[#items + 1] = { id = id, name = J.QuestName(id), targets = { req.target } }
		end
	end
	return items
end

local function stillInGroup(req)
	if req.demo then
		return demo ~= nil
	end
	for _, u in ipairs(P.GroupUnits()) do
		if u.online and u.name == req.target.name then
			return true
		end
	end
	return false
end

-- why a request has to wait, or nil
local function holdReason()
	if InCombatLockdown and InCombatLockdown() then
		return "combat"
	end
	if IsInInstance and IsInInstance() then
		return "instance"
	end
	if current or queue[1] then
		return "sharing"
	end
end

function handlers.R(payload, sender, session)
	local f = { strsplit(";", payload) }
	if f[1] ~= VERSION or not sharing() then
		return
	end
	local m = members[session]
	local req = {
		from = sender, session = session, ids = decodeIDs(f[2]), dungeon = f[3] ~= "" and f[3] or nil, at = GetTime(),
		target = { name = m and m.name or shortName(sender), surname = m and m.surname, guid = m and m.guid },
		who = m and P.Name(m) or shortName(sender),
	}
	for i = #requests, 1, -1 do
		if requests[i].session == session then
			table.remove(requests, i)
		end
	end
	requests[#requests + 1] = req
	ns.Debug.Log("ask", req.who .. " asked us to share " .. (f[2] or "") .. (holdReason() and (", holding: " .. holdReason()) or ""))
	reply(req, "H")
	P.TryShowRequest()
end

function P.TryShowRequest()
	if showing or not requests[1] or holdReason() then
		return
	end
	local req = table.remove(requests, 1)
	if not stillInGroup(req) or GetTime() - req.at > HELD_MAX then
		return P.TryShowRequest()
	end
	local items = requestItems(req)
	if #items == 0 then
		reply(req, "X", "has nothing left to share")
		return P.TryShowRequest()
	end
	showing, req.shownAt, req.items = req, GetTime(), items
	reply(req, "W")
	if ns.ShowShareRequest then
		ns.ShowShareRequest(req)
	end
end

local function closeRequest()
	showing = nil
	if ns.HideShareRequest then
		ns.HideShareRequest()
	end
	C_Timer.After(1, function() P.TryShowRequest() end)
end

-- the popup's Share button (a click, so the game allows the first share)
function P.AcceptRequest()
	local req = showing
	if not req then
		return
	end
	local items = requestItems(req)
	if req.preview then
		ns.Print("(demo) This is where " .. #items .. " quests would start going out to " .. req.who .. ".")
	elseif #items > 0 then
		reply(req, "S")
		P.ShareQuests(items)
	else
		reply(req, "X", "has nothing left to share")
	end
	closeRequest()
end

function P.DeclineRequest(reason)
	local req = showing
	if not req then
		return
	end
	reply(req, "X", reason or "said not now")
	closeRequest()
end

function P.ClearRequests()
	asks, requests = {}, {}
	if showing then
		showing = nil
		if ns.HideShareRequest then
			ns.HideShareRequest()
		end
	end
end

local tick = 0
local requestTicker = CreateFrame("Frame")
requestTicker:SetScript("OnUpdate", function(_, elapsed)
	tick = tick + elapsed
	if tick < 1 then
		return
	end
	tick = 0
	if next(asks) and sweepAsks() then
		ns.RefreshAll()
	end
	for _, m in pairs(members) do
		if m.missingSince then
			pcall(P.GroupChanged)
			break
		end
	end
	if showing and GetTime() - showing.shownAt > POPUP_SECONDS then
		P.DeclineRequest("didn't see it in time")
	elseif requests[1] then
		P.TryShowRequest()
	end
end)

local DEMO_NAMES = {
	{ "Brannor", "Ashfall" }, { "Cyrene", "Vale" }, { "Hesper", "Lane" }, { "Dorrik", "Gale" }, { "Isolde", "Marsh" },
	{ "Fenmar", "Crow" }, { "Ellowyn", "Thorne" }, { "Jorund", "Pike" }, { "Kaela", "Frost" }, { "Aldric", "Stone" },
	{ "Gruuk", "Ironhide" }, { "Lysa", "Moor" }, { "Orvin", "Teal" }, { "Pella", "Wren" },
}
local DEMO_CLASSES = {
	Alliance = { "WARRIOR", "PALADIN", "PRIEST", "MAGE", "ROGUE", "WARLOCK", "HUNTER", "DRUID" },
	Horde = { "WARRIOR", "SHAMAN", "PRIEST", "MAGE", "ROGUE", "WARLOCK", "HUNTER", "DRUID" },
}
local DEMO_RACE = { Alliance = "Human", Horde = "Orc" }

local function prereqSteps(quest)
	local chain, steps = J.ChainOf(quest.id), {}
	if type(chain) == "table" then
		for i = 1, J.ChainPrereqEnd(quest, chain) do
			local s = chain[i]
			if type(s) == "table" and s.id then
				steps[#steps + 1] = s.id
			end
		end
	end
	return steps
end

-- per quest (j = its place in the dungeon's list): fills completed (c) and log (l, true = finished)
local DEMO_PROFILES = {
	-- most in hand, one in four still to get (chains: first step in the log)
	prepared = function(quest, j, steps, _, _, c, l)
		local pick = j % 4
		if pick == 1 then
			if steps[1] then
				l[steps[1]] = false
			end
			return
		end
		for _, id in ipairs(steps) do
			c[id] = true
		end
		if pick == 2 then
			l[quest.id] = false
		elseif pick == 3 then
			l[quest.id] = true
		else
			c[quest.id] = true
		end
	end,
	-- out-levelled dungeons all done; the rest in the log, chains done
	veteran = function(quest, j, steps, dungeon, level, c, l)
		for _, id in ipairs(steps) do
			c[id] = true
		end
		if dungeon.max < level or j % 3 == 0 then
			c[quest.id] = true
		else
			l[quest.id] = false
		end
	end,
	-- below the dungeons, a few chains begun
	behind = function(_, j, steps, _, _, c)
		if steps[2] and j % 2 == 1 then
			c[steps[1]] = true
		end
	end,
	-- nothing yet: everything is something you could share
	fresh = function() end,
}
local PROFILE_ORDER = { "prepared", "veteran", "behind", "fresh" }
local PROFILE_LEVEL = { prepared = 0, veteran = 3, behind = -7, fresh = 1 }

local function demoSnapshot(profile, level)
	local completed, log = {}, {}
	local fill = DEMO_PROFILES[profile]
	for _, dungeon in ipairs(J.Dungeons()) do
		for j, quest in ipairs(dungeon.page.quests or {}) do
			if type(quest) == "table" and quest.id then
				fill(quest, j, prereqSteps(quest), dungeon, level, completed, log)
			end
		end
	end
	return completed, log
end

-- classes for the pretend members: first one with a class quest near your level that isn't yours
local function demoClasses(faction, count)
	local pool, mine = DEMO_CLASSES[faction] or DEMO_CLASSES.Alliance, select(2, UnitClass("player"))
	local level, first = ns.PlayerLevel(), nil
	for _, dungeon in ipairs(J.Dungeons()) do
		if not first and ns.Readiness.NearLevel(dungeon, level) then
			for _, quest in ipairs(dungeon.page.quests or {}) do
				local only = type(quest) == "table" and quest.classOnly
				for _, token in ipairs(type(only) == "table" and only or { only }) do
					token = tostring(token):upper()
					for _, c in ipairs(pool) do
						if not first and token ~= mine and c == token then
							first = token
						end
					end
				end
			end
		end
	end
	local list, used = {}, {}
	if first then
		list[1], used[first] = first, true
	end
	local i = 0
	while #list < count do
		i = i + 1
		local token = pool[(i - 1) % #pool + 1]
		if (not used[token] and token ~= mine) or i > #pool * 2 then
			list[#list + 1], used[token] = token, true
		end
	end
	return list
end

-- /wprep demo party: you and four sharing, each a different profile.
-- /wprep demo raid: fifteen, the same profiles, one not sharing, one offline. Not saved.
function P.ToggleDemo(kind)
	if demo and (not kind or demo.kind == kind) then
		demo = nil
		members = {}
		P.ClearRequests()
		P.StopSharing()
		changed()
		return false
	end
	local raid = kind == "raid"
	local count = raid and 14 or 4
	local ok, faction = pcall(UnitFactionGroup, "player")
	faction = ok and DEMO_RACE[faction] and faction or "Alliance"
	local classes = demoClasses(faction, count)
	local myLevel = ns.PlayerLevel()
	local okCap, cap = pcall(GetMaxLevelForPlayerExpansion)
	cap = okCap and tonumber(cap) or 60
	demo = { kind = kind, raid = raid, units = {} }
	members = {}
	for i = 1, count do
		local d = DEMO_NAMES[i]
		local online = not (raid and i == count)
		local shares = not (raid and i == count - 1)
		local unit = { unit = "demo" .. i, name = d[1], surname = d[2], guid = "Demo-" .. i, online = online,
			subgroup = raid and (math.floor(i / 5) + 1) or 1 }
		demo.units[#demo.units + 1] = unit
		if online and shares then
			local profile = PROFILE_ORDER[(i - 1) % #PROFILE_ORDER + 1]
			local level = math.min(cap, math.max(1, myLevel + PROFILE_LEVEL[profile] + (raid and (i % 3) or 0)))
			local completed, log = demoSnapshot(profile, level)
			local m = { session = "demo" .. i, sender = d[1], guid = unit.guid, name = d[1], surname = d[2], seq = 0, at = GetTime(),
				fdj = J.Version(), profile = profile, canAsk = true }
			-- most of what they hold can be shared; every seventh can't
			local shareable = {}
			for id in pairs(log) do
				if id % 7 ~= 0 then
					shareable[id] = true
				end
			end
			m.snapshot = snapshotFrom(m, { class = classes[i], race = DEMO_RACE[faction], raceName = DEMO_RACE[faction], faction = faction,
				level = level, completed = completed, log = log, shareable = shareable, items = {} })
			members[m.session] = m
		end
	end
	changed()
	return true
end

-- every member we have data for, for the debug report
function P.DebugMembers()
	local list = {}
	for _, m in pairs(members) do
		list[#list + 1] = m
	end
	table.sort(list, function(a, b) return tostring(a.name) < tostring(b.name) end)
	return list
end

-- a pretend member answers a request: held, then on screen, then sharing
function demoAnswer(session)
	local steps = { { 1, "H" }, { 3, "W" }, { 6, "S" } }
	for _, step in ipairs(steps) do
		C_Timer.After(step[1], function()
			if demo and asks[session] then
				handlers.A(VERSION .. ";" .. step[2] .. ";", nil, session)
				if step[2] == "S" then
					ns.Print("(demo) " .. tostring(asks[session].name) .. " would be sharing them with you now.")
				end
			end
		end)
	end
end

-- /wprep demo request: a pretend member asks you for quests in your log
function P.DemoRequest()
	if not demo then
		P.ToggleDemo("party")
	end
	local ids, count = {}, 0
	for _, id in ipairs(J.AllQuestIDs()) do
		if J.InLog(id) and J.IsShareable(id) then
			ids[id], count = true, count + 1
		end
	end
	local m = members["demo4"] or select(2, next(members))
	local req = { from = m.sender, session = m.session, ids = ids, at = GetTime(), demo = true,
		target = { name = m.name, surname = m.surname, guid = m.guid }, who = P.Name(m) }
	-- nothing shareable in your log: a look at the popup with three of the selected dungeon's quests
	if count == 0 then
		local dungeon = ns.SelectedDungeon and ns.SelectedDungeon() or J.Dungeons()[1]
		req.preview, req.dungeon = {}, dungeon and dungeon.name
		for _, quest in ipairs(dungeon and dungeon.page.quests or {}) do
			if type(quest) == "table" and quest.id and #req.preview < 3 then
				req.preview[#req.preview + 1] = { id = quest.id, name = quest.name, targets = { req.target } }
			end
		end
		count = #req.preview
		ns.Print("(demo) Nothing shareable in your quest log, so this is a preview: Share won't send anything.")
	end
	table.insert(requests, req)
	local why = holdReason()
	ns.Print("(demo) " .. req.who .. " asked you to share " .. count .. (count == 1 and " quest" or " quests") .. "."
		.. (why and " It shows once you're out of combat, out of instances and not sharing." or ""))
	P.TryShowRequest()
end

function P.DemoKind()
	return demo and demo.kind
end

-- Testing: a pretend member built from a full payload, as if it arrived (Tools/harness.lua)
function P.Receive(kind, payload, sender, session)
	handlers[kind](payload, sender, session)
end

P.EncodeIDs, P.DecodeIDs, P.FullPayload = encodeIDs, decodeIDs, function()
	local live = ns.Characters.ReadLive()
	sent = sent or { seq = 0, level = live.level, completed = {}, log = {} }
	return fullPayload(live)
end
