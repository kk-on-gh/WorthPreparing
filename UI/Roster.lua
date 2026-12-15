local ns = WorthPreparing
local Skin = ns.Skin
local C = ns.Characters

-- Every saved character against every dungeon: dungeons down the side, characters across the top.
local NAME_WIDTH, COL_MIN, COL_MAX = 210, 86, 130
local ROW_HEIGHT, HEADER_HEIGHT, FOOTER_HEIGHT = 22, 40, 32

local DUNGEON_FILTERS = {
	{ value = "act", text = "Ones someone can act on" },
	{ value = "all", text = "All dungeons and raids" },
}

StaticPopupDialogs["WPREP_FORGET_CHARACTER"] = {
	text = "Forget %s? Worth Preparing will learn about them again the next time you log in on them.",
	button1 = "Forget",
	button2 = "Cancel",
	OnAccept = function(_, key)
		C.Forget(key)
		ns.RefreshAll()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

local pane, box, scroll, child, headerBar, footerBar, empty, charactersButton, pageBar
local headers, footers, rows = {}, {}, {}
local page = 1

local function columns()
	return C.List()
end

-- every character with a tick: shown or hidden (Roster, the Viewing picker, "Also ready"). The one logged in always shows
function ns.FillCharactersMenu(root, onChange)
	root:CreateTitle("Characters to show")
	local hidden = ns.GetSettings().rosterHidden
	for _, snapshot in ipairs(C.List(true)) do
		local key = snapshot.key
		local current = C.IsCurrent(key)
		local label = C.Name(snapshot) .. " (" .. tostring(snapshot.level or "?") .. ")" .. (current and ", you" or "")
		local check = root:CreateCheckbox(label, function() return current or not hidden[key] end, function()
			if not current then
				C.SetHidden(key, not hidden[key])
				ns.RefreshAll()
				if onChange then
					onChange()
				end
			end
		end)
		if current and check.SetEnabled then
			check:SetEnabled(false)
		end
	end
end

-- "All characters (4)", "3 of 4 characters"
function ns.CharactersShownText()
	local total, hiddenCount = #C.List(true), C.HiddenCount()
	return hiddenCount > 0 and ((total - hiddenCount) .. " of " .. total .. " characters") or ("All characters (" .. total .. ")")
end

local function charactersMenu(owner)
	Skin.ContextMenu(owner, function(_, root) ns.FillCharactersMenu(root) end)
end

-- what a cell shows: short text and its color, or "" for nothing worth showing
local function cellText(result)
	local v = result.verdict
	if v == "none" then
		return "No quests", { 0.42, 0.42, 0.42 }
	elseif v == "done" then
		return "Done", ns.COLORS.done
	end
	local short, _, color = ns.Readiness.Describe(result)
	return short, color
end

local function cellTooltip(self)
	local snapshot, dungeon = self.snapshot, self.dungeon
	if not (snapshot and dungeon) then
		return
	end
	local result = ns.Readiness.Evaluate(dungeon, snapshot)
	local _, long, color = ns.Readiness.Describe(result)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(dungeon.name, 1, 1, 1)
	GameTooltip:AddLine(C.Name(snapshot), C.ClassColor(snapshot))
	GameTooltip:AddLine(long, color[1], color[2], color[3], true)
	local lists = { { "missing", "Get first" }, { "turnin", "Turn in" } }
	for _, group in ipairs(lists) do
		local names = {}
		for _, row in ipairs(result.rows) do
			if row.state == group[1] then
				names[#names + 1] = row.name
			end
		end
		if #names > 0 then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(group[2] .. ":", 1, 0.82, 0)
			for _, name in ipairs(names) do
				GameTooltip:AddLine("  " .. name, 0.9, 0.9, 0.9)
			end
		end
	end
	if not C.IsCurrent(snapshot.key) then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("As of " .. ns.RelativeTime(snapshot.updated), 0.6, 0.6, 0.6)
	end
	GameTooltip:AddLine("Click to see it in Dungeons & Raids", 0.5, 0.5, 0.5)
	GameTooltip:Show()
end

local function headerTooltip(self)
	local snapshot = self.snapshot
	if not snapshot then
		return
	end
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
	GameTooltip:SetText(C.Describe(snapshot), C.ClassColor(snapshot))
	GameTooltip:AddLine(snapshot.realm or "", 0.7, 0.7, 0.7)
	if C.IsCurrent(snapshot.key) then
		GameTooltip:AddLine("You're playing this character.", 0.35, 0.9, 0.45)
	else
		GameTooltip:AddLine("Updated " .. ns.RelativeTime(snapshot.updated) .. ". Logging in on them brings it up to date.", 0.7, 0.7, 0.7, true)
		GameTooltip:AddLine("Right-click to hide or forget", 0.5, 0.5, 0.5)
	end
	GameTooltip:Show()
end

local function headerMenu(self)
	local snapshot = self.snapshot
	if not snapshot or C.IsCurrent(snapshot.key) then
		return
	end
	Skin.ContextMenu(self, function(_, root)
		root:CreateTitle(C.Name(snapshot))
		root:CreateButton("Hide this character", function()
			C.SetHidden(snapshot.key, true)
			ns.RefreshAll()
		end)
		root:CreateButton("Forget this character", function()
			StaticPopup_Show("WPREP_FORGET_CHARACTER", C.Name(snapshot), nil, snapshot.key)
		end)
	end)
end

local function getHeader(i)
	local h = headers[i]
	if h then
		return h
	end
	h = CreateFrame("Button", nil, headerBar)
	h:RegisterForClicks("RightButtonUp")
	h.name = Skin.Text(h, "ARTWORK", "GameFontHighlight")
	h.name:SetPoint("TOP", 0, -4)
	h.name:SetPoint("LEFT", 2, 0)
	h.name:SetPoint("RIGHT", -2, 0)
	h.name:SetWordWrap(false)
	h.meta = Skin.Text(h, "ARTWORK", "GameFontHighlightSmall")
	h.meta:SetPoint("TOP", h.name, "BOTTOM", 0, -2)
	h.mark = h:CreateTexture(nil, "ARTWORK")
	h.mark:SetPoint("BOTTOMLEFT", 6, 1)
	h.mark:SetPoint("BOTTOMRIGHT", -6, 1)
	h.mark:SetHeight(2)
	Skin.Accent(h.mark, 0.9)
	local hover = h:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	Skin.Hover(hover, 0.06)
	h:SetScript("OnEnter", headerTooltip)
	h:SetScript("OnLeave", function() GameTooltip:Hide() end)
	h:SetScript("OnClick", headerMenu)
	headers[i] = h
	return h
end

-- a column's totals: ready over missing
local function getFooter(i)
	local f = footers[i]
	if not f then
		f = CreateFrame("Frame", nil, footerBar)
		f:SetHeight(FOOTER_HEIGHT)
		f.ready = Skin.Text(f, "ARTWORK", "GameFontHighlightSmall")
		f.ready:SetPoint("BOTTOMLEFT", f, "LEFT", 0, 1)
		f.ready:SetPoint("BOTTOMRIGHT", f, "RIGHT", 0, 1)
		f.missing = Skin.Text(f, "ARTWORK", "GameFontHighlightSmall")
		f.missing:SetPoint("TOPLEFT", f, "LEFT", 0, -1)
		f.missing:SetPoint("TOPRIGHT", f, "RIGHT", 0, -1)
		for _, line in ipairs({ f.ready, f.missing }) do
			line:SetJustifyH("CENTER")
			line:SetWordWrap(false)
		end
		footers[i] = f
	end
	return f
end

local function setCount(line, n, word, color)
	color = n > 0 and color or ns.COLORS.locked
	line:SetText(n .. " " .. word)
	line:SetTextColor(color[1], color[2], color[3])
end

local function getRow(i)
	local row = rows[i]
	if row then
		return row
	end
	row = CreateFrame("Frame", nil, child)
	row:SetHeight(ROW_HEIGHT)
	row.stripe = row:CreateTexture(nil, "BACKGROUND")
	row.stripe:SetAllPoints()
	Skin.Hover(row.stripe, 0.04)
	row.name = Skin.Text(row, "ARTWORK", "GameFontHighlightSmall")
	row.name:SetPoint("LEFT", 8, 0)
	row.name:SetWidth(NAME_WIDTH - 52)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.level = Skin.Text(row, "ARTWORK", "GameFontDisableSmall")
	row.level:SetPoint("RIGHT", row, "LEFT", NAME_WIDTH - 6, 0)
	row.level:SetJustifyH("RIGHT")
	row.cells = {}
	rows[i] = row
	return row
end

local function getCell(row, i)
	local cell = row.cells[i]
	if cell then
		return cell
	end
	cell = CreateFrame("Button", nil, row)
	cell:SetHeight(ROW_HEIGHT)
	cell.text = Skin.Text(cell, "ARTWORK", "GameFontHighlightSmall")
	cell.text:SetPoint("CENTER")
	local hover = cell:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	Skin.CellHover(hover, 0.1)
	cell:SetScript("OnEnter", cellTooltip)
	cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
	cell:SetScript("OnClick", function(self)
		if self.snapshot and self.dungeon then
			ns.ViewDungeonAs(self.snapshot.key, self.dungeon.name)
		end
	end)
	row.cells[i] = cell
	return cell
end

local ACTIONABLE = { missing = true, ready = true, turnin = true, after = true }

function ns.RefreshRoster()
	if not pane or not pane:IsShown() then
		return
	end
	local settings = ns.GetSettings()
	local all = columns()
	local width = math.max(200, box:GetWidth() - 30)
	local fit = math.max(1, math.floor((width - NAME_WIDTH) / COL_MIN))
	local pages = math.max(1, math.ceil(#all / fit))
	page = math.min(page, pages)
	local shown = {}
	for i = (page - 1) * fit + 1, math.min(#all, page * fit) do
		shown[#shown + 1] = all[i]
	end
	local colWidth = #shown > 0 and math.min(COL_MAX, (width - NAME_WIDTH) / #shown) or COL_MIN

	pageBar:Set(page, pages)

	local hiddenCount = C.HiddenCount()
	local total = #C.List(true)
	charactersButton:SetText(hiddenCount > 0 and ("Characters (" .. (total - hiddenCount) .. " of " .. total .. ")") or "Characters")

	for i, snapshot in ipairs(shown) do
		local h = getHeader(i)
		h.snapshot = snapshot
		h:ClearAllPoints()
		h:SetPoint("TOPLEFT", headerBar, "TOPLEFT", NAME_WIDTH + (i - 1) * colWidth, 0)
		h:SetSize(colWidth, HEADER_HEIGHT)
		h.name:SetText(C.Name(snapshot))
		h.name:SetTextColor(C.ClassColor(snapshot))
		h.meta:SetText("Lv " .. tostring(snapshot.level or "?"))
		h.mark:SetShown(C.IsCurrent(snapshot.key))
		h:Show()
	end
	for i = #shown + 1, #headers do
		headers[i]:Hide()
	end

	local counts = {}
	for i = 1, #shown do
		counts[i] = { ready = 0, missing = 0 }
	end
	local rowIndex = 0
	for _, dungeon in ipairs(ns.Journal.Dungeons()) do
		local line, act = {}, false
		for i, snapshot in ipairs(shown) do
			local result = ns.Readiness.Evaluate(dungeon, snapshot)
			line[i] = result
			act = act or ACTIONABLE[result.verdict] == true
		end
		-- every character on the Roster, not just this page
		local hiddenByAll = #all > 0
		for _, snapshot in ipairs(all) do
			hiddenByAll = hiddenByAll and ns.IsDungeonHidden(dungeon.name, snapshot.key)
		end
		if (act or settings.rosterAllDungeons) and not hiddenByAll then
			rowIndex = rowIndex + 1
			local row = getRow(rowIndex)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, -(rowIndex - 1) * ROW_HEIGHT)
			row:SetPoint("RIGHT", child, "RIGHT", 0, 0)
			row.stripe:SetShown(rowIndex % 2 == 0)
			row.name:SetText(dungeon.name)
			row.level:SetText(dungeon.levelText or "")
			for i, snapshot in ipairs(shown) do
				local cell = getCell(row, i)
				cell.snapshot, cell.dungeon = snapshot, dungeon
				cell:ClearAllPoints()
				cell:SetPoint("LEFT", row, "LEFT", NAME_WIDTH + (i - 1) * colWidth, 0)
				cell:SetWidth(colWidth)
				local text, color = cellText(line[i])
				cell.text:SetText(text)
				if color then
					cell.text:SetTextColor(color[1], color[2], color[3])
				end
				cell:Show()
				local v = line[i].verdict
				if v == "ready" then
					counts[i].ready = counts[i].ready + 1
				elseif v == "missing" then
					counts[i].missing = counts[i].missing + 1
				end
			end
			for i = #shown + 1, #row.cells do
				row.cells[i]:Hide()
			end
			row:Show()
		end
	end
	for i = rowIndex + 1, #rows do
		rows[i]:Hide()
	end
	child:SetHeight(math.max(1, rowIndex * ROW_HEIGHT))

	for i = 1, #shown do
		local f = getFooter(i)
		f:ClearAllPoints()
		f:SetPoint("LEFT", footerBar, "LEFT", NAME_WIDTH + (i - 1) * colWidth, 0)
		f:SetWidth(colWidth)
		setCount(f.ready, counts[i].ready, "ready", ns.COLORS.ready)
		setCount(f.missing, counts[i].missing, "missing", ns.COLORS.missing)
		f:Show()
	end
	for i = #shown + 1, #footers do
		footers[i]:Hide()
	end

	if #all <= 1 then
		empty:SetText("Log in on your other characters once with Worth Preparing on, and they'll show up here.")
		empty:Show()
	elseif rowIndex == 0 then
		empty:SetText("Nothing to act on for these characters. Try \"All dungeons and raids\".")
		empty:Show()
	else
		empty:Hide()
	end
end

function ns.BuildRosterPanel(parent)
	pane = parent
	local settings = ns.GetSettings()

	local dungeonFilter = ns.CreateDropdown(parent, DUNGEON_FILTERS,
		function(value) return (settings.rosterAllDungeons and "all" or "act") == value end,
		function(value)
			settings.rosterAllDungeons = value == "all"
			ns.RefreshAll()
		end, 190, 22)
	dungeonFilter:SetPoint("TOPLEFT", 12, -6)
	ns.AttachHookTooltip(dungeonFilter, "Which dungeons and raids to list: only the ones at least one character can do something about, or every one.\n\nA dungeon stays out of both when every character on the Roster hid it on the Dungeons tab.")

	charactersButton = ns.CreateButton(parent, "Characters", 150, 22, function(self) charactersMenu(self) end,
		"Pick which characters show, here, in the Viewing picker and in \"Also ready\". Hidden ones come back from here, "
			.. "or from Options, Characters.")
	charactersButton:SetPoint("LEFT", dungeonFilter, "RIGHT", 8, 0)

	local hint = ns.CreateLabel(parent, "Click a cell to open it in Dungeons & Raids. Right-click a name to hide or forget it.", "GameFontDisableSmall")
	hint:SetPoint("RIGHT", parent, "TOPRIGHT", -14, -17)
	hint:SetJustifyH("RIGHT")

	box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	box:SetPoint("TOPLEFT", 12, -34)
	box:SetPoint("BOTTOMRIGHT", -12, 0)
	ns.ApplyPanelBackdrop(box, 0.4)
	ns.RegisterTourTarget("roster.grid", box)

	headerBar = CreateFrame("Frame", nil, box)
	headerBar:SetPoint("TOPLEFT", 4, -4)
	headerBar:SetPoint("TOPRIGHT", -26, -4)
	headerBar:SetHeight(HEADER_HEIGHT)
	local headerLine = headerBar:CreateTexture(nil, "ARTWORK")
	headerLine:SetPoint("BOTTOMLEFT")
	headerLine:SetPoint("BOTTOMRIGHT")
	headerLine:SetHeight(1)
	Skin.Line(headerLine, 0.25)

	local corner = Skin.Text(headerBar, "ARTWORK", "GameFontNormalSmall")
	corner:SetPoint("BOTTOMLEFT", 8, 8)
	corner:SetText("Dungeon")
	Skin.Section(corner)

	footerBar = CreateFrame("Frame", nil, box)
	footerBar:SetHeight(FOOTER_HEIGHT)
	local function placeFooter(paged)
		footerBar:ClearAllPoints()
		if paged then
			footerBar:SetPoint("BOTTOMLEFT", pageBar, "TOPLEFT", 0, 2)
			footerBar:SetPoint("BOTTOMRIGHT", pageBar, "TOPRIGHT", -22, 2)
		else
			footerBar:SetPoint("BOTTOMLEFT", 4, 4)
			footerBar:SetPoint("BOTTOMRIGHT", -26, 4)
		end
	end
	pageBar = ns.CreatePageBar(box, function()
		page = math.max(1, page - 1)
		ns.RefreshAll()
	end, function()
		page = page + 1
		ns.RefreshAll()
	end, "More characters", placeFooter)
	pageBar:SetPoint("BOTTOMLEFT", 4, 4)
	pageBar:SetPoint("BOTTOMRIGHT", -4, 4)
	placeFooter(false)
	local footerLine = footerBar:CreateTexture(nil, "ARTWORK")
	footerLine:SetPoint("TOPLEFT")
	footerLine:SetPoint("TOPRIGHT")
	footerLine:SetHeight(1)
	Skin.Line(footerLine, 0.25)

	scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", headerBar, "BOTTOMLEFT", 0, -2)
	scroll:SetPoint("BOTTOMRIGHT", footerBar, "TOPRIGHT", 0, 2)
	ns.SetGentleScroll(scroll)
	Skin.ScrollBar(scroll)
	child = CreateFrame("Frame", nil, scroll)
	child:SetSize(1, 1)
	scroll:SetScrollChild(child)
	scroll:SetScript("OnSizeChanged", function(_, width)
		child:SetWidth(width)
		ns.RefreshAll()
	end)

	empty = ns.CreateLabel(box, "", "GameFontDisable")
	empty:SetPoint("CENTER")
	empty:SetWidth(420)
	empty:SetJustifyH("CENTER")
	empty:Hide()
end
