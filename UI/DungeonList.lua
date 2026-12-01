local ns = WorthPreparing
local Skin = ns.Skin

local ROW_HEIGHT = 38

local FILTERS = {
	{ value = "level", text = "Around my level" },
	{ value = "ready", text = "Ready to go in" },
	{ value = "open", text = "Quests to get" },
	{ value = "class", text = "Has class quests" },
	{ value = "done", text = "Finished dungeons" },
	{ value = "all", text = "All dungeons" },
	{ value = "hidden", text = "Hidden dungeons" },
}

local pane, scroll, child, characterDropdown
local rows = {}

-- ns.selectedDungeon: a name, nil (not chosen yet: suggest one) or false (nothing matched: none open)
function ns.SelectedDungeon()
	if ns.selectedDungeon == false then
		return nil
	end
	if ns.selectedDungeon then
		local dungeon = ns.Journal.Find(ns.selectedDungeon)
		if dungeon then
			return dungeon
		end
	end
	local suggested = ns.Readiness.SuggestedDungeon()
	ns.selectedDungeon = suggested and suggested.name
	return suggested
end

-- opened from elsewhere (Roster, Guide Me, the tour) stays pinned even if the filter has nothing,
-- until you change the filter, search or character yourself
function ns.SelectDungeon(name)
	ns.selectedDungeon, ns.openedElsewhere = name, true
	ns.RefreshAll()
end

local function levelColor(dungeon)
	local mid = math.floor((dungeon.min + dungeon.max) / 2)
	if GetQuestDifficultyColor then
		local ok, color = pcall(GetQuestDifficultyColor, mid)
		if ok and type(color) == "table" and color.r then
			return color.r, color.g, color.b
		end
	end
	return 0.8, 0.8, 0.8
end

local rowMenu

local function createRow(index)
	local row = CreateFrame("Button", nil, child)
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
	row:SetPoint("RIGHT", child, "RIGHT", 0, 0)

	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	Skin.Hover(hover, 0.08)

	row.selected = row:CreateTexture(nil, "BACKGROUND")
	row.selected:SetAllPoints()
	Skin.Accent(row.selected, 0.16)
	row.selected:Hide()

	row.edge = row:CreateTexture(nil, "ARTWORK")
	row.edge:SetPoint("TOPLEFT")
	row.edge:SetPoint("BOTTOMLEFT")
	row.edge:SetWidth(2)
	Skin.Accent(row.edge, 0.9)
	row.edge:Hide()

	row.name = Skin.Text(row, "ARTWORK", "GameFontHighlight")
	row.name:SetPoint("TOPLEFT", 10, -5)
	row.name:SetPoint("RIGHT", -86, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)

	row.meta = Skin.Text(row, "ARTWORK", "GameFontHighlightSmall")
	row.meta:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
	row.meta:SetPoint("RIGHT", -86, 0)
	row.meta:SetJustifyH("LEFT")
	row.meta:SetWordWrap(false)

	row.verdict = Skin.Text(row, "ARTWORK", "GameFontHighlightSmall")
	row.verdict:SetPoint("RIGHT", -8, 0)
	row.verdict:SetJustifyH("RIGHT")

	row.dot = row:CreateTexture(nil, "ARTWORK")
	row.dot:SetSize(8, 8)
	row.dot:SetTexture("Interface\\AddOns\\" .. ns.name .. "\\Media\\Circle.png")
	row.dot:SetPoint("RIGHT", row.verdict, "LEFT", -5, 0)

	local line = row:CreateTexture(nil, "BORDER")
	line:SetPoint("BOTTOMLEFT", 6, 0)
	line:SetPoint("BOTTOMRIGHT", -6, 0)
	line:SetHeight(1)
	Skin.Line(line, 0.12)

	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			rowMenu(self)
		else
			ns.SelectDungeon(self.dungeonName)
		end
	end)
	rows[index] = row
	return row
end

local searchText = ""

-- a class quest this character still has to do here: its class token, else nil
local function openClassQuest(result)
	for _, row in ipairs(result.rows) do
		local class = row.quest.classOnly
		if class and row.state ~= "done" and row.state ~= "dungeondone" and row.state ~= "after" then
			return type(class) == "table" and class[1] or class
		end
	end
end

local function visible(dungeon, result, filter, level)
	-- typing searches every dungeon, whatever the filter, hidden ones too
	if searchText ~= "" then
		return ns.Journal.MatchesQuery(dungeon, searchText)
	end
	-- "Finished dungeons" still lists the ones "Hide finished dungeons" takes out
	local key = ns.viewingKey
	local hidden = ns.IsDungeonListHidden(dungeon, result, key)
		and not (filter == "done" and not ns.IsDungeonHidden(dungeon.name, key))
	if filter == "hidden" or hidden then
		return filter == "hidden" and hidden
	end
	if filter == "all" then
		return true
	elseif filter == "class" then
		return openClassQuest(result) ~= nil
	elseif filter == "ready" then
		return result.verdict == "ready"
	elseif filter == "done" then
		return result.verdict == "done"
	elseif filter == "open" then
		return result.verdict == "missing" or result.verdict == "ready" or result.verdict == "turnin" or result.verdict == "after"
	end
	return ns.Readiness.NearLevel(dungeon, level)
end

local pinnedLabel, noneLabel
local LABEL_HEIGHT = 20

-- what an empty filter means, in words
local NONE_TEXT = {
	level = "Nothing around your level.",
	ready = "Nothing is ready to go in yet.",
	open = "No quests to get right now.",
	class = "No class quests left to do.",
	done = "No finished dungeons yet.",
	all = "No dungeons.",
	hidden = "No hidden dungeons. Right-click a dungeon in the list to hide it.",
}

local function noneText(filter)
	if searchText ~= "" then
		return "No dungeon or quest matches \"" .. searchText .. "\"."
	end
	return NONE_TEXT[filter] or "Nothing to show."
end

local function fill(row, dungeon, result, selected)
	row.dungeonName = dungeon.name
	row.name:SetText(dungeon.name)
	local r, g, b = levelColor(dungeon)
	local guiding = ns.Guide.Active() == dungeon.name
	local class = openClassQuest(result)
	local classColor = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[tostring(class):upper()]
	row.meta:SetText(ns.ColorText("Level " .. (dungeon.levelText or (dungeon.min .. "-" .. dungeon.max)), { r, g, b })
		.. (class and ns.ColorText("   class quest", classColor and { classColor.r, classColor.g, classColor.b } or { 1, 1, 1 }) or "")
		.. (guiding and ns.ColorText("   guiding", ns.COLORS.inside) or "")
		.. (ns.IsDungeonListHidden(dungeon, result, ns.viewingKey) and ns.ColorText("   hidden", ns.COLORS.locked) or ""))
	local short, _, color = ns.Readiness.Describe(result)
	row.verdict:SetText(short)
	row.verdict:SetTextColor(color[1], color[2], color[3])
	row.dot:SetVertexColor(color[1], color[2], color[3])
	local isSelected = selected and selected.name == dungeon.name
	row.selected:SetShown(isSelected)
	row.edge:SetShown(isSelected)
	row:Show()
end

local function place(row, y)
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", 0, -y)
	row:SetPoint("RIGHT", child, "RIGHT", 0, 0)
end

-- the first dungeon the filter lets through
local function firstMatch()
	local settings = ns.GetSettings()
	local viewing = ns.ViewingCharacter()
	local level = viewing and viewing.level or ns.PlayerLevel()
	for _, dungeon in ipairs(ns.Journal.Dungeons()) do
		if visible(dungeon, ns.Readiness.Evaluate(dungeon, viewing), settings.listFilter, level) then
			return dungeon
		end
	end
end

rowMenu = function(row)
	local name = row.dungeonName
	if not name then
		return
	end
	local dungeon = ns.Journal.Find(name)
	if not dungeon then
		return
	end
	local key = ns.viewingKey
	local result = ns.Readiness.Evaluate(dungeon, ns.ViewingCharacter())
	Skin.ContextMenu(row, function(_, root)
		root:CreateTitle(name)
		if ns.IsDungeonListHidden(dungeon, result, key) then
			root:CreateButton("Show it in the list again", function() ns.SetDungeonHidden(name, false, key) end)
		else
			root:CreateButton("Hide this dungeon", function()
				local wasOpen = ns.selectedDungeon == name
				ns.SetDungeonHidden(name, true, key)
				-- the open one goes too: open the first one left, or none
				if wasOpen and searchText == "" and ns.GetSettings().listFilter ~= "hidden" then
					local first = firstMatch()
					ns.selectedDungeon, ns.openedElsewhere = first and first.name or false, false
					ns.RefreshAll()
				end
			end)
		end
	end)
end

function ns.RefreshDungeonList()
	if not pane then
		return
	end
	local settings = ns.GetSettings()
	local selected = ns.SelectedDungeon()
	local viewing = ns.ViewingCharacter()
	local level = viewing and viewing.level or ns.PlayerLevel()
	if characterDropdown then
		characterDropdown:Refresh()
	end
	local shown, y = 0, 0
	local pinned
	noneLabel:Hide()
	local matches = {}
	for _, dungeon in ipairs(ns.Journal.Dungeons()) do
		local result = ns.Readiness.Evaluate(dungeon, viewing)
		if visible(dungeon, result, settings.listFilter, level) then
			matches[#matches + 1] = { dungeon = dungeon, result = result }
		elseif selected and selected.name == dungeon.name then
			pinned = { dungeon = dungeon, result = result }
		end
	end
	-- nothing matches what you picked: nothing open, rather than a leftover that looks like a match
	if #matches == 0 and pinned and not ns.openedElsewhere then
		pinned, selected, ns.selectedDungeon = nil, nil, false
	elseif ns.selectedDungeon == false and matches[1] then
		selected = matches[1].dungeon
		ns.selectedDungeon = selected.name
	end
	for _, m in ipairs(matches) do
		shown = shown + 1
		local row = rows[shown] or createRow(shown)
		place(row, y)
		fill(row, m.dungeon, m.result, selected)
		y = y + ROW_HEIGHT
	end
	-- opened from elsewhere (Roster, the guide, the tour) but not in this filter: below the rest, labelled
	pinnedLabel:SetShown(pinned ~= nil)
	pinnedLabel:SetText(searchText ~= "" and "Open, not in this search" or "Open, not in this filter")
	if pinned and shown == 0 then
		noneLabel:SetText(noneText(settings.listFilter))
		noneLabel:ClearAllPoints()
		noneLabel:SetPoint("TOPLEFT", 10, -10)
		noneLabel:SetPoint("RIGHT", child, "RIGHT", -10, 0)
		noneLabel:Show()
		y = y + 16 + noneLabel:GetStringHeight()
	end
	if pinned then
		pinnedLabel:ClearAllPoints()
		pinnedLabel:SetPoint("TOPLEFT", 10, -(y + 6))
		y = y + LABEL_HEIGHT
		shown = shown + 1
		local row = rows[shown] or createRow(shown)
		place(row, y)
		fill(row, pinned.dungeon, pinned.result, selected)
		y = y + ROW_HEIGHT
	end
	for i = shown + 1, #rows do
		rows[i]:Hide()
	end
	pane.empty:SetShown(shown == 0)
	if shown == 0 and ns.Journal.Available() then
		local try = searchText == "" and settings.listFilter ~= "all" and settings.listFilter ~= "hidden"
		pane.empty:SetText(noneText(settings.listFilter) .. (try and "\n\nTry \"All dungeons\"." or ""))
	end
	child:SetHeight(math.max(1, y))
end

function ns.BuildDungeonList(parent)
	pane = parent
	local settings = ns.GetSettings()

	local filter = ns.CreateDropdown(parent, FILTERS, function(value) return settings.listFilter == value end, function(value)
		settings.listFilter = value
		ns.openedElsewhere = false
		-- picking a filter yourself: open its first dungeon if the open one doesn't fit, or none
		local selected = ns.SelectedDungeon()
		local first = firstMatch()
		local viewing = ns.ViewingCharacter()
		local level = viewing and viewing.level or ns.PlayerLevel()
		if not first then
			ns.selectedDungeon = false
		elseif not selected or not visible(selected, ns.Readiness.Evaluate(selected, viewing), value, level) then
			ns.selectedDungeon = first.name
		end
		ns.RefreshAll()
	end, 140, 22)
	filter:SetPoint("TOPLEFT", 0, -2)
	ns.AttachHookTooltip(filter, "Which dungeons to list.\n\nRight-click a dungeon to hide it for this character. Hidden ones only show under \"Hidden dungeons\" and in searches.\n\nA dungeon you open from elsewhere (the Roster, Guide Me) that doesn't fit shows at the bottom, under \"Open, not in this filter\", until you change the filter.")

	characterDropdown = ns.CreateDropdown(parent, function()
		local options = {}
		for _, snapshot in ipairs(ns.Characters.List()) do
			local r, g, b = ns.Characters.ClassColor(snapshot)
			options[#options + 1] = { value = snapshot.key,
				text = ns.ColorText(ns.Characters.Name(snapshot), { r, g, b }) .. " (" .. tostring(snapshot.level or "?") .. ")" }
		end
		if #options == 0 then
			options[1] = { value = "", text = UnitName("player") or "You" }
		end
		return options
	end, function(value)
		local current = ns.viewingKey or ns.Characters.CurrentKey() or ""
		return value == current
	end, function(value)
		ns.openedElsewhere = false
		ns.SetViewing(value ~= "" and value or nil)
	end, 140, 22)
	characterDropdown:SetPoint("LEFT", filter, "RIGHT", 4, 0)
	characterDropdown:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
	ns.AttachHookTooltip(characterDropdown, "Whose quests to show. Goes back to the character you're playing each time the window opens.\n\nOther characters are as of their last logout; the Roster tab shows them all side by side.")
	ns.RegisterTourTarget("dungeons.character", characterDropdown)

	local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	local search = ns.CreateSearchBox(parent, "Search all dungeons, quests or short names (bfd, zf)", function(text)
		searchText = text
		ns.openedElsewhere = false
		ns.RefreshAll()
	end)
	search:SetPoint("TOPLEFT", 0, -30)
	search:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
	search:SetScript("OnEnterPressed", function(self)
		local first = firstMatch()
		if first then
			ns.SelectDungeon(first.name)
		end
		self:ClearFocus()
	end)
	ns.AttachHookTooltip(search, "Searches every dungeon, whatever the filter: by name, by short name (bfd, smgy, zf...) or by any of its quests.\n\nEnter opens the first match. Escape or the x clears it.")
	ns.RegisterTourTarget("dungeons.search", search)

	box:SetPoint("TOPLEFT", 0, -56)
	box:SetPoint("BOTTOMRIGHT", 0, 0)
	ns.ApplyPanelBackdrop(box, 0.4)
	ns.RegisterTourTarget("dungeons.list", box)
	ns.RegisterTourTarget("dungeons.filter", filter)

	scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 4, -4)
	scroll:SetPoint("BOTTOMRIGHT", -26, 4)
	ns.SetGentleScroll(scroll)
	Skin.ScrollBar(scroll)
	child = CreateFrame("Frame", nil, scroll)
	child:SetSize(1, 1)
	scroll:SetScrollChild(child)
	scroll:SetScript("OnSizeChanged", function(_, width) child:SetWidth(width) end)

	pinnedLabel = ns.CreateLabel(child, "Open, not in this filter", "GameFontDisableSmall")
	noneLabel = ns.CreateLabel(child, "", "GameFontHighlight")
	noneLabel:SetJustifyH("LEFT")
	noneLabel:SetWordWrap(true)
	noneLabel:Hide()
	pinnedLabel:Hide()

	parent.empty = ns.CreateLabel(box, "Nothing to show. Try \"All dungeons\".", "GameFontDisableSmall")
	parent.empty:SetPoint("TOPLEFT", 12, -20)
	parent.empty:SetPoint("RIGHT", -12, 0)
	parent.empty:SetJustifyH("CENTER")
	parent.empty:SetWordWrap(true)
	parent.empty:Hide()

	if not ns.Journal.Available() then
		parent.empty:SetText("ForeverDungeonJournal isn't loaded.")
	end
end
