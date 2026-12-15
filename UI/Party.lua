local ns = WorthPreparing
local Skin = ns.Skin
local P = ns.Party
local J = ns.Journal

-- Your group's dungeon quests: dungeons on the left with how the group stands, the picked
-- dungeon's quests against each member on the right, and sharing what you can hand out.
local LIST_WIDTH, LIST_ROW = 290, 36
local QUEST_WIDTH, COL_MIN, COL_MAX = 230, 78, 120
local QUEST_ROW, HEAD_HEIGHT = 22, 44
local ACTIONABLE = { missing = true, ready = true, turnin = true, after = true }

local DUNGEON_FILTERS = {
	{ value = "act", text = "Ones the group can act on" },
	{ value = "all", text = "All dungeons and raids" },
}
local RAID_FILTERS = {
	{ value = "group", text = "My subgroup" },
	{ value = "raid", text = "Whole raid" },
}

local pane, shareCheck, statusText, raidFilter, listChild, listScroll, detail, emptyText
local matrixHead, matrixChild, matrixScroll, shareButton, askButton, shareStatus, silentText, pageBar
local listRows, heads, questRows = {}, {}, {}
local selected -- the Party tab's own pick, used when the Dungeons tab hasn't one

-- one dungeon for both tabs: picking here opens it on the Dungeons tab too (pinned if its filter hides it)
local function choose(name)
	selected = name
	ns.selectedDungeon, ns.openedElsewhere = name, true
	ns.RefreshAll()
end
local page = 1

-- you, then everyone sharing (your subgroup only in a raid, unless "Whole raid")
local function people()
	local list = {}
	local key, name = ns.Characters.CurrentKey()
	local me = ns.Characters.Get(key) or {}
	list[1] = { you = true, name = name or "You", class = me.class or select(2, UnitClass("player")) }
	local mine = P.MySubgroup()
	local whole = ns.GetSettings().partyWholeRaid
	for _, entry in ipairs(P.Members()) do
		if whole or not P.InRaid() or entry.unit.subgroup == mine then
			list[#list + 1] = { name = P.Name(entry.member), class = entry.member.snapshot.class, snapshot = entry.member.snapshot }
		end
	end
	return list
end

local function classColor(class)
	local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if color then
		return { color.r, color.g, color.b }
	end
	return { 1, 1, 1 }
end

-- everyone here hid it (you on the Dungeons tab, members in what they share); older versions hide nothing
local function hiddenByAll(dungeon, crowd)
	for _, person in ipairs(crowd) do
		if person.you then
			if not ns.IsDungeonHidden(dungeon.name) then
				return false
			end
		elseif not (person.snapshot.hidden and person.snapshot.hidden[dungeon.name]) then
			return false
		end
	end
	return #crowd > 0
end

local function evaluate(dungeon, person)
	return ns.Readiness.Evaluate(dungeon, person.snapshot)
end

-- what one person's row for a quest says, short
local function cellFor(row)
	local C = ns.COLORS
	if not row then
		return "-", C.locked
	end
	local s = row.state
	if s == "missing" then
		if row.stepFinished then
			return "Turn in step", C.missing
		elseif row.stepInLog then
			return "Step in log", C.missing
		end
		return row.step and "Chain" or "Get", C.missing
	elseif s == "turnin" then
		return "Turn in", C.inside
	elseif s == "have" then
		return "In log", C.ready
	elseif s == "inside" then
		return "Inside", C.inside
	elseif s == "low" then
		return "Too low", C.locked
	elseif s == "after" then
		return "After run", C.inside
	end
	return "Done", C.done
end

-- quests in your log that at least one member could accept right now
-- { { id, name, targets = { members who need it } } }: a member's own rows already leave out what
-- isn't for their class, faction or level, and what they've done
local function shareable(crowd, results)
	local items, byID = {}, {}
	for i, person in ipairs(crowd) do
		local snap = person.snapshot
		if not person.you and snap then
			for _, row in ipairs(results[i].rows) do
				local id = row.step and row.step.id or row.quest.id
				-- already in their log, or done: the game would only say "already on that quest"
				if row.state == "missing" and snap.log[id] == nil and not snap.completed[id] then
					local item = byID[id]
					if item == nil then
						item = (J.InLog(id) and J.IsShareable(id)) and { id = id, targets = {},
							name = row.step and (row.step.name or J.StepDetails(id).name) or row.quest.name } or false
						byID[id] = item
						if item then
							items[#items + 1] = item
						end
					end
					if item then
						item.targets[#item.targets + 1] = { name = snap.name, surname = snap.surname, guid = snap.guid }
					end
				end
			end
		end
	end
	return items, byID
end

-- List

local function summary(results)
	local ready, missing, low, after, turnin, counted = 0, 0, 0, 0, 0, 0
	for _, result in ipairs(results) do
		local v = result.verdict
		if v ~= "none" then
			counted = counted + 1
		end
		if v == "ready" then
			ready = ready + 1
		elseif v == "missing" then
			missing = missing + 1
		elseif v == "low" and (result.need or 0) > 0 then
			low = low + 1
		elseif v == "after" then
			after = after + 1
		elseif v == "turnin" then
			turnin = turnin + 1
		end
	end
	local C = ns.COLORS
	if counted == 0 then
		return "", C.locked
	elseif missing > 0 then
		return missing .. " missing", C.missing
	elseif ready == counted then
		return "All ready", C.ready
	elseif ready > 0 then
		return ready .. "/" .. counted .. " ready", C.ready
	elseif turnin > 0 then
		return "Turn in", C.inside
	elseif low > 0 then
		return "Too low", C.locked
	elseif after > 0 then
		return "Continued", C.inside
	end
	return "", C.done
end

local function getListRow(i)
	local row = listRows[i]
	if row then
		return row
	end
	row = CreateFrame("Button", nil, listChild)
	row:SetHeight(LIST_ROW)
	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	Skin.Hover(hover, 0.08)
	row.selected = row:CreateTexture(nil, "BACKGROUND")
	row.selected:SetAllPoints()
	Skin.Accent(row.selected, 0.16)
	row.name = Skin.Text(row, "ARTWORK", "GameFontHighlight")
	row.name:SetPoint("TOPLEFT", 8, -4)
	row.name:SetPoint("RIGHT", -96, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.level = Skin.Text(row, "ARTWORK", "GameFontDisableSmall")
	row.level:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
	row.verdict = Skin.Text(row, "ARTWORK", "GameFontHighlightSmall")
	row.verdict:SetPoint("RIGHT", -8, 0)
	row:SetScript("OnClick", function(self)
		choose(self.dungeonName)
	end)
	listRows[i] = row
	return row
end

-- Matrix

local function getHead(i)
	local h = heads[i]
	if h then
		return h
	end
	h = CreateFrame("Frame", nil, matrixHead)
	h.name = Skin.Text(h, "ARTWORK", "GameFontHighlightSmall")
	h.name:SetPoint("TOP", 0, -4)
	h.name:SetPoint("LEFT", 2, 0)
	h.name:SetPoint("RIGHT", -2, 0)
	h.name:SetWordWrap(false)
	h.verdict = Skin.Text(h, "ARTWORK", "GameFontHighlightSmall")
	h.verdict:SetPoint("TOP", h.name, "BOTTOM", 0, -3)
	h.mark = h:CreateTexture(nil, "ARTWORK")
	h.mark:SetPoint("BOTTOMLEFT", 6, 1)
	h.mark:SetPoint("BOTTOMRIGHT", -6, 1)
	h.mark:SetHeight(2)
	Skin.Accent(h.mark, 0.9)
	heads[i] = h
	return h
end

local function cellTooltip(self)
	if not self.row and not self.person then
		return
	end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(self.questName or "", 1, 1, 1)
	local color = classColor(self.person.class)
	GameTooltip:AddLine(self.person.you and "You" or self.person.name, color[1], color[2], color[3])
	if self.row then
		GameTooltip:AddLine(self.row.text or "", 0.9, 0.9, 0.9, true)
		if self.row.stepInLog and self.row.thenText then
			GameTooltip:AddLine(ns.Clean(self.row.thenText), 0.6, 0.8, 1, true)
		end
	elseif self.why then
		GameTooltip:AddLine((self.person.you and "Not for you: " or "Not for them: ") .. self.why, 0.7, 0.7, 0.7, true)
	else
		GameTooltip:AddLine("Not for them (class, faction or race).", 0.7, 0.7, 0.7, true)
	end
	GameTooltip:Show()
end

local function getQuestRow(i)
	local row = questRows[i]
	if row then
		return row
	end
	row = CreateFrame("Frame", nil, matrixChild)
	row:SetHeight(QUEST_ROW)
	row.stripe = row:CreateTexture(nil, "BACKGROUND")
	row.stripe:SetAllPoints()
	Skin.Hover(row.stripe, 0.04)
	row.name = Skin.Text(row, "ARTWORK", "GameFontHighlightSmall")
	row.name:SetPoint("LEFT", 8, 0)
	row.name:SetWidth(QUEST_WIDTH - 64)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.share = ns.CreateButton(row, "Share", 52, 18, function(self)
		P.ShareQuests(self.items or {})
	end, function()
		local lines = {}
		for _, item in ipairs(row.share.items or {}) do
			local names = {}
			for _, t in ipairs(item.targets or {}) do
				names[#names + 1] = t.name
			end
			lines[#lines + 1] = "Shares " .. ns.Clean(item.name or "?") .. " with " .. table.concat(names, ", ") .. "."
		end
		return table.concat(lines, "\n") .. "\n\nThat's what they need next here. It waits for each of them to answer."
	end)
	row.share:SetPoint("RIGHT", row, "LEFT", QUEST_WIDTH - 4, 0)
	row.cells = {}
	questRows[i] = row
	return row
end

local function getCell(row, i)
	local cell = row.cells[i]
	if cell then
		return cell
	end
	cell = CreateFrame("Button", nil, row)
	cell:SetHeight(QUEST_ROW)
	cell.text = Skin.Text(cell, "ARTWORK", "GameFontHighlightSmall")
	cell.text:SetPoint("CENTER")
	local hover = cell:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	Skin.CellHover(hover, 0.1)
	cell:SetScript("OnEnter", cellTooltip)
	cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
	row.cells[i] = cell
	return cell
end

local function refreshMatrix(dungeon, crowd)
	local width = math.max(200, detail:GetWidth() - 30)
	local fit = math.max(1, math.floor((width - QUEST_WIDTH) / COL_MIN))
	local pages = math.max(1, math.ceil(#crowd / fit))
	page = math.min(page, pages)
	local shown = {}
	for i = (page - 1) * fit + 1, math.min(#crowd, page * fit) do
		shown[#shown + 1] = crowd[i]
	end
	local colWidth = #shown > 0 and math.min(COL_MAX, (width - QUEST_WIDTH) / #shown) or COL_MIN
	pageBar:Set(page, pages)

	local results, allResults = {}, {}
	for i, person in ipairs(crowd) do
		allResults[i] = evaluate(dungeon, person)
	end
	for i, person in ipairs(shown) do
		results[i] = evaluate(dungeon, person)
		local h = getHead(i)
		h:ClearAllPoints()
		h:SetPoint("TOPLEFT", matrixHead, "TOPLEFT", QUEST_WIDTH + (i - 1) * colWidth, 0)
		h:SetSize(colWidth, HEAD_HEIGHT)
		local color = classColor(person.class)
		h.name:SetText(person.you and "You" or person.name)
		h.name:SetTextColor(color[1], color[2], color[3])
		local short, _, vcolor = ns.Readiness.Describe(results[i])
		h.verdict:SetText(short)
		h.verdict:SetTextColor(vcolor[1], vcolor[2], vcolor[3])
		h.mark:SetShown(person.you == true)
		h:Show()
	end
	for i = #shown + 1, #heads do
		heads[i]:Hide()
	end

	-- every quest anyone has, in the dungeon's own order
	local order, byPerson, whyNot = {}, {}, {}
	for i in ipairs(shown) do
		byPerson[i], whyNot[i] = {}, {}
		for _, row in ipairs(results[i].rows) do
			byPerson[i][row.quest.id] = row
		end
		for _, u in ipairs(results[i].unavailable or {}) do
			whyNot[i][u.quest.id] = u.reason
		end
	end
	local seen = {}
	for _, quest in ipairs(dungeon.page.quests or {}) do
		if type(quest) == "table" and quest.id and not seen[quest.id] then
			for i in ipairs(shown) do
				if byPerson[i][quest.id] then
					seen[quest.id] = true
					order[#order + 1] = quest
					break
				end
			end
		end
	end

	local toShare, shareSet = shareable(crowd, allResults)
	local status = P.ShareStatus()
	if status and status.manual then
		shareButton.mode = "next"
		shareButton:SetText("Share next (" .. status.index .. " of " .. status.total .. ")")
		shareButton:SetEnabled(true)
	elseif status then
		shareButton.mode = "stop"
		shareButton:SetText("Stop sharing")
		shareButton:SetEnabled(true)
	else
		shareButton.mode = "share"
		shareButton:SetText(#toShare > 0 and ("Share " .. #toShare .. (#toShare == 1 and " quest" or " quests")) or "Nothing to share")
		shareButton:SetEnabled(#toShare > 0)
	end
	shareButton.items = toShare

	-- the member holding the most of what you're missing here, if they can share it
	local best = crowd[1] and crowd[1].you and P.AskCandidates(allResults[1].rows)[1]
	askButton.candidate, askButton.dungeonName = best, dungeon.name
	askButton:SetText(best and ("Ask " .. best.member.name .. " for " .. #best.ids) or "Nothing to ask for")
	askButton:SetEnabled(best ~= nil)

	if status then
		local waiting = #status.waiting > 0 and (", waiting on " .. table.concat(status.waiting, ", ")) or ""
		shareStatus:SetText("Sharing " .. status.index .. " of " .. status.total .. ": " .. (status.name or "") .. waiting)
	else
		shareStatus:SetText(P.AskStatus() or "")
	end

	for index, quest in ipairs(order) do
		local row = getQuestRow(index)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -(index - 1) * QUEST_ROW)
		row:SetPoint("RIGHT", matrixChild, "RIGHT", 0, 0)
		row.stripe:SetShown(index % 2 == 0)
		row.name:SetText(quest.name)
		-- this quest, or the chain step a member is on, that you can hand out
		local ids, added = {}, {}
		local function offer(id)
			if shareSet[id] and not added[id] then
				added[id] = true
				ids[#ids + 1] = shareSet[id]
			end
		end
		offer(quest.id)
		for i, person in ipairs(crowd) do
			if not person.you then
				for _, prow in ipairs(allResults[i].rows) do
					if prow.quest.id == quest.id and prow.step then
						offer(prow.step.id)
					end
				end
			end
		end
		row.share.items = ids
		row.share:SetShown(#ids > 0)
		for i, person in ipairs(shown) do
			local cell = getCell(row, i)
			cell:ClearAllPoints()
			cell:SetPoint("LEFT", row, "LEFT", QUEST_WIDTH + (i - 1) * colWidth, 0)
			cell:SetWidth(colWidth)
			local prow = byPerson[i][quest.id]
			local why = not prow and whyNot[i][quest.id]
			local text, color = cellFor(prow)
			if why then
				text, color = person.you and "Not yours" or "Not theirs", ns.COLORS.locked
			end
			cell.text:SetText(text)
			cell.text:SetTextColor(color[1], color[2], color[3])
			cell.row, cell.person, cell.questName, cell.why = prow, person, quest.name, why
			cell:Show()
		end
		for i = #shown + 1, #row.cells do
			row.cells[i]:Hide()
		end
		row:Show()
	end
	for i = #order + 1, #questRows do
		questRows[i]:Hide()
	end
	matrixChild:SetHeight(math.max(1, #order * QUEST_ROW))
end

function ns.RefreshParty()
	if not pane or not pane:IsShown() then
		return
	end
	local settings = ns.GetSettings()
	shareCheck:SetChecked(settings.shareParty)
	local grouped = P.InGroup()
	local inRaid = P.InRaid()
	raidFilter:SetShown(inRaid)

	local crowd = grouped and people() or {}
	local silent = grouped and P.Silent() or {}
	if not grouped then
		statusText:SetText("Not in a group")
	else
		local total = #P.GroupUnits()
		statusText:SetText((#crowd - 1) .. " of " .. total .. " group members share")
	end

	if not grouped or #crowd <= 1 then
		local offline = {}
		for _, u in ipairs(grouped and P.Offline() or {}) do
			offline[#offline + 1] = u.name
		end
		local text
		if not grouped then
			text = "You're not in a group. Join one, and anyone in it who shares their quests shows up here."
		elseif #offline > 0 then
			text = "Nobody online in your group shares their quests right now.\n\nOffline: " .. table.concat(offline, ", ")
				.. ". They show up again when they log back in."
		else
			text = "Nobody else in your group shares their quests yet. They need Worth Preparing with sharing turned on (the box at the top)."
		end
		emptyText:SetText(text)
		emptyText:Show()
		detail:Hide()
		pane.listBox:Hide()
		for _, row in ipairs(listRows) do
			row:Hide()
		end
		return
	end
	emptyText:Hide()
	detail:Show()
	pane.listBox:Show()

	local names, gone = {}, {}
	for _, u in ipairs(silent) do
		names[#names + 1] = u.name
	end
	for _, u in ipairs(P.Offline()) do
		gone[#gone + 1] = u.name
	end
	local parts = {}
	if #names > 0 then
		parts[#parts + 1] = "Not sharing: " .. table.concat(names, ", ")
	end
	if #gone > 0 then
		parts[#parts + 1] = "Offline: " .. table.concat(gone, ", ")
	end
	silentText:SetText(table.concat(parts, "   "))

	-- the list
	local shown = 0
	local firstActionable
	local inside = J.DungeonsForInstance()[1]
	-- the dungeon open on the Dungeons tab, when there is one
	if type(ns.selectedDungeon) == "string" and J.Find(ns.selectedDungeon) then
		selected = ns.selectedDungeon
	end
	for _, dungeon in ipairs(J.Dungeons()) do
		local results, act = {}, false
		for i, person in ipairs(crowd) do
			results[i] = evaluate(dungeon, person)
			act = act or ACTIONABLE[results[i].verdict] == true
		end
		local listed = not hiddenByAll(dungeon, crowd)
		firstActionable = firstActionable or (act and listed and dungeon.name)
		if (listed and (act or settings.partyAllDungeons)) or selected == dungeon.name then
			shown = shown + 1
			local row = getListRow(shown)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, -(shown - 1) * LIST_ROW)
			row:SetPoint("RIGHT", listChild, "RIGHT", 0, 0)
			row.dungeonName = dungeon.name
			row.name:SetText(dungeon.name)
			row.level:SetText("Level " .. (dungeon.levelText or "?"))
			local text, color = summary(results)
			row.verdict:SetText(text)
			row.verdict:SetTextColor(color[1], color[2], color[3])
			row:Show()
		end
	end
	for i = shown + 1, #listRows do
		listRows[i]:Hide()
	end
	listChild:SetHeight(math.max(1, shown * LIST_ROW))

	if not (selected and J.Find(selected)) then
		selected = (inside and inside.name) or firstActionable or (J.Dungeons()[1] and J.Dungeons()[1].name)
	end
	for i = 1, shown do
		listRows[i].selected:SetShown(listRows[i].dungeonName == selected)
	end
	local dungeon = selected and J.Find(selected)
	if dungeon then
		detail.title:SetText(dungeon.name)
		refreshMatrix(dungeon, crowd)
	end
end

function ns.SelectPartyDungeon(name)
	choose(name)
end

function ns.BuildPartyPanel(parent)
	pane = parent
	local settings = ns.GetSettings()

	shareCheck = ns.CreateSmallCheckbox(parent, 24, settings.shareParty, function(checked)
		P.SetSharing(checked)
		ns.RefreshAll()
	end)
	shareCheck:SetPoint("TOPLEFT", 18, -5)
	local shareLabel = ns.CreateLabel(parent, "Share my dungeon quests with my group", "GameFontHighlightSmall")
	shareLabel:SetPoint("LEFT", shareCheck, "RIGHT", 4, 0)
	ns.AttachHookTooltip(shareCheck, "Sends your dungeon quest progress (level, quests done, your quest log, the dungeons you hid) to your party or raid, "
		.. "and only to them, so their Worth Preparing can show it. Off unless you turn it on.\n\n"
		.. "You see anyone who shares either way.")
	ns.RegisterTourTarget("party.share", { shareCheck, shareLabel })

	local dungeonFilter = ns.CreateDropdown(parent, DUNGEON_FILTERS,
		function(value) return (settings.partyAllDungeons and "all" or "act") == value end,
		function(value)
			settings.partyAllDungeons = value == "all"
			ns.RefreshAll()
		end, 190, 22)
	dungeonFilter:SetPoint("LEFT", shareLabel, "RIGHT", 16, 0)
	ns.AttachHookTooltip(dungeonFilter, "Which dungeons and raids to list: only the ones someone here can do something about, or every one.\n\n"
		.. "One stays out of both when everyone here hid it on their Dungeons & Raids tab.")

	raidFilter = ns.CreateDropdown(parent, RAID_FILTERS,
		function(value) return (settings.partyWholeRaid and "raid" or "group") == value end,
		function(value)
			settings.partyWholeRaid = value == "raid"
			page = 1
			ns.RefreshAll()
		end, 130, 22)
	raidFilter:SetPoint("LEFT", dungeonFilter, "RIGHT", 8, 0)

	statusText = ns.CreateLabel(parent, "", "GameFontDisableSmall")
	statusText:SetPoint("RIGHT", parent, "TOPRIGHT", -14, -17)
	statusText:SetJustifyH("RIGHT")

	emptyText = ns.CreateLabel(parent, "", "GameFontDisable")
	emptyText:SetPoint("CENTER", 0, 20)
	emptyText:SetWidth(440)
	emptyText:SetJustifyH("CENTER")

	-- left: dungeons
	local listBox = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	listBox:SetPoint("TOPLEFT", 12, -34)
	listBox:SetPoint("BOTTOMLEFT", 12, 0)
	listBox:SetWidth(LIST_WIDTH)
	ns.ApplyPanelBackdrop(listBox, 0.4)
	listScroll = CreateFrame("ScrollFrame", nil, listBox, "UIPanelScrollFrameTemplate")
	listScroll:SetPoint("TOPLEFT", 4, -4)
	listScroll:SetPoint("BOTTOMRIGHT", -26, 4)
	ns.SetGentleScroll(listScroll)
	Skin.ScrollBar(listScroll)
	listChild = CreateFrame("Frame", nil, listScroll)
	listChild:SetSize(1, 1)
	listScroll:SetScrollChild(listChild)
	listScroll:SetScript("OnSizeChanged", function(_, width) listChild:SetWidth(width) end)

	-- right: the picked dungeon
	detail = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	detail:SetPoint("TOPLEFT", listBox, "TOPRIGHT", 8, 0)
	detail:SetPoint("BOTTOMRIGHT", -12, 0)
	ns.ApplyPanelBackdrop(detail, 0.4)
	ns.RegisterTourTarget("party.matrix", detail)

	detail.title = Skin.Text(detail, "ARTWORK", "GameFontNormalLarge")
	detail.title:SetPoint("TOPLEFT", 12, -10)
	detail.title:SetPoint("RIGHT", -150, 0)
	detail.title:SetJustifyH("LEFT")
	detail.title:SetWordWrap(false)
	Skin.Heading(detail.title)

	shareButton = ns.CreateButton(detail, "Nothing to share", 140, 22, function(self)
		if self.mode == "stop" then
			P.StopSharing()
		elseif self.mode == "next" then
			P.ShareNext()
		else
			P.ShareQuests(self.items or {})
		end
	end, "Shares every quest in your log for this dungeon that someone in your group can take right now. "
		.. "One at a time: the next goes out once everyone who needs this one has answered (accepted, declined, busy...).")
	shareButton:SetPoint("TOPRIGHT", -10, -8)

	askButton = ns.CreateButton(detail, "Nothing to ask for", 150, 22, function(self)
		if self.candidate then
			P.Ask(self.candidate, self.dungeonName)
		end
	end, function()
		local c = askButton.candidate
		if not c then
			return "Asks someone in your group to share quests you're missing here, when they have them and the game lets them share.\n\n"
				.. "Nobody can right now."
		end
		local names = {}
		for _, id in ipairs(c.ids) do
			names[#names + 1] = "- " .. ns.Clean(J.QuestName(id))
		end
		return "Asks " .. P.Name(c.member) .. " to share what they have that you're missing here:\n" .. table.concat(names, "\n")
			.. "\n\nThey get a small popup once they're out of combat and out of the dungeon."
	end)
	askButton:SetPoint("RIGHT", shareButton, "LEFT", -6, 0)
	detail.title:SetPoint("RIGHT", askButton, "LEFT", -8, 0)
	ns.RegisterTourTarget("party.askButton", askButton)

	shareStatus = ns.CreateLabel(detail, "", "GameFontHighlightSmall")
	shareStatus:SetPoint("TOPRIGHT", shareButton, "BOTTOMRIGHT", 0, -4)
	shareStatus:SetJustifyH("RIGHT")
	shareStatus:SetTextColor(ns.COLORS.inside[1], ns.COLORS.inside[2], ns.COLORS.inside[3])
	ns.RegisterTourTarget("party.shareButton", shareButton)

	silentText = ns.CreateLabel(detail, "", "GameFontDisableSmall")
	silentText:SetPoint("TOPLEFT", detail.title, "BOTTOMLEFT", 0, -4)
	silentText:SetPoint("RIGHT", -12, 0)
	silentText:SetWordWrap(false)

	matrixHead = CreateFrame("Frame", nil, detail)
	matrixHead:SetPoint("TOPLEFT", 4, -50)
	matrixHead:SetPoint("TOPRIGHT", -26, -50)
	matrixHead:SetHeight(HEAD_HEIGHT)
	local headLine = matrixHead:CreateTexture(nil, "ARTWORK")
	headLine:SetPoint("BOTTOMLEFT")
	headLine:SetPoint("BOTTOMRIGHT")
	headLine:SetHeight(1)
	Skin.Line(headLine, 0.25)
	local corner = Skin.Text(matrixHead, "ARTWORK", "GameFontNormalSmall")
	corner:SetPoint("BOTTOMLEFT", 8, 8)
	corner:SetText("Quest")
	Skin.Section(corner)

	matrixScroll = CreateFrame("ScrollFrame", nil, detail, "UIPanelScrollFrameTemplate")
	matrixScroll:SetPoint("TOPLEFT", matrixHead, "BOTTOMLEFT", 0, -2)
	local function placeScroll(paged)
		matrixScroll:ClearAllPoints()
		matrixScroll:SetPoint("TOPLEFT", matrixHead, "BOTTOMLEFT", 0, -2)
		if paged then
			matrixScroll:SetPoint("BOTTOMRIGHT", pageBar, "TOPRIGHT", -22, 2)
		else
			matrixScroll:SetPoint("BOTTOMRIGHT", -26, 4)
		end
	end
	pageBar = ns.CreatePageBar(detail, function()
		page = math.max(1, page - 1)
		ns.RefreshAll()
	end, function()
		page = page + 1
		ns.RefreshAll()
	end, "More group members", placeScroll)
	pageBar:SetPoint("BOTTOMLEFT", 4, 4)
	pageBar:SetPoint("BOTTOMRIGHT", -4, 4)
	placeScroll(false)
	ns.SetGentleScroll(matrixScroll)
	Skin.ScrollBar(matrixScroll)
	matrixChild = CreateFrame("Frame", nil, matrixScroll)
	matrixChild:SetSize(1, 1)
	matrixScroll:SetScrollChild(matrixChild)
	matrixScroll:SetScript("OnSizeChanged", function(_, width)
		matrixChild:SetWidth(width)
		ns.RefreshAll()
	end)

	parent.listBox = listBox
end
