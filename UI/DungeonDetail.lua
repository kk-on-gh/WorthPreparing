local ns = WorthPreparing
local Skin = ns.Skin

local CIRCLE = "Interface\\AddOns\\" .. ns.name .. "\\Media\\Circle.png"

local GROUPS = {
	{ key = "missing", title = "Get before going in", states = { missing = true } },
	{ key = "turnin", title = "Turn in", states = { turnin = true } },
	{ key = "inside", title = "Picked up inside", states = { inside = true } },
	{ key = "have", title = "In your log", states = { have = true } },
	{ key = "after", title = "After the run", states = { after = true } },
	{ key = "low", title = "Not yet: level too low", states = { low = true } },
	{ key = "done", title = "Done", states = { done = true, dungeondone = true } },
}

local STATE_COLOR = {
	missing = "missing", turnin = "inside", have = "ready", inside = "inside", after = "inside", low = "locked", done = "done", dungeondone = "done",
}

local STEP_MARKS = {
	done = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t ",
	log = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:12|t ",
}
local STEP_WHEN = {
	dungeon = "  (done inside)",
	inside = "  (picked up inside)",
	after = "  (after the run)",
}

-- "Paladin quest", in the class's color
local function classTag(data)
	local class = data.quest.classOnly
	if type(class) == "table" then
		class = class[1]
	end
	if type(class) ~= "string" then
		return ""
	end
	class = class:upper()
	local name = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or (class:sub(1, 1) .. class:sub(2):lower())
	local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	return ns.ColorText("   " .. name .. " quest", color and { color.r, color.g, color.b } or { 1, 1, 1 })
end

-- "step 2 of 4 before going in", "continues after the run"
local function chainTag(data)
	local chain = data.chain
	if not chain or data.state == "done" or data.state == "dungeondone" then
		return ""
	end
	local parts = {}
	if chain.before >= 2 and chain.beforeDone < chain.before then
		parts[#parts + 1] = "step " .. (chain.beforeDone + 1) .. " of " .. chain.before .. " before going in"
	end
	if chain.after and data.state ~= "turnin" then
		parts[#parts + 1] = "continues after the run"
	end
	if #parts == 0 then
		return ""
	end
	return ns.ColorText("   " .. table.concat(parts, ", "), { 0.85, 0.72, 0.45 })
end

local pane, header, scroll, child
local unavailableToggle, drawRow
local rowPool, headerPool = {}, {}

local function setPulsing(btn, on)
	if on and not btn.pulse then
		local glow = Skin.CreateGlow(btn)
		local pulse = (glow or btn):CreateAnimationGroup()
		pulse:SetLooping("BOUNCE")
		local fade = pulse:CreateAnimation("Alpha")
		fade:SetFromAlpha(1)
		fade:SetToAlpha(glow and 0.1 or 0.35)
		fade:SetDuration(1)
		fade:SetSmoothing("IN_OUT")
		btn.pulse, btn.glow = pulse, glow
	end
	if not btn.pulse then
		return
	end
	if btn.glow then
		btn.glow:SetShown(on)
	end
	if on and not btn.pulse:IsPlaying() then
		btn.pulse:Play()
	elseif not on then
		btn.pulse:Stop()
		if not btn.glow then
			btn:SetAlpha(1)
		end
	end
end

local function formatDistance(yards)
	if not yards then
		return nil
	end
	if yards >= 1000 then
		return string.format("%.1fk yd", yards / 1000)
	end
	return math.floor(yards + 0.5) .. " yd"
end

local function getHeader(index)
	local fs = headerPool[index]
	if not fs then
		fs = Skin.Text(child, "ARTWORK", "GameFontNormal")
		fs:SetJustifyH("LEFT")
		headerPool[index] = fs
	end
	return fs
end

-- the part of a row in your own log (the step it's on, what comes after the run, else the quest), if any
local function loggedQuest(row)
	if ns.ViewingCharacter() or not ns.Journal.HasQuestLog() then
		return nil
	end
	for _, id in ipairs({ row.afterID or false, row.step and row.step.id or false, row.quest.id }) do
		if id and ns.Journal.InLog(id) then
			return id
		end
	end
end

local function rowTooltip(self)
	local row = self.data
	if not row then
		return
	end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(row.name, 1, 1, 1)
	local quest = row.quest
	if quest.level then
		GameTooltip:AddLine("Level " .. quest.level .. (quest.requires and (", needs " .. quest.requires) or ""), 0.8, 0.8, 0.8)
	end
	if row.attunement then
		GameTooltip:AddLine("Attunement: needed to enter, done once it's turned in", 0.35, 0.8, 1, true)
	end
	if quest.objective then
		GameTooltip:AddLine(ns.Clean(quest.objective), 1, 0.82, 0, true)
	end
	if quest.pickup then
		GameTooltip:AddLine("Starts: " .. ns.Clean(quest.pickup), 0.8, 0.8, 0.8, true)
	end
	if quest.turnin then
		GameTooltip:AddLine("Ends: " .. ns.Clean(quest.turnin), 0.8, 0.8, 0.8, true)
	end
	if row.chain and #row.chain.steps > 1 then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Chain", 1, 0.82, 0)
		for _, step in ipairs(row.chain.steps) do
			local mark = STEP_MARKS[step.state] or "     "
			local r, g, b = 1, 1, 1
			if step.state == "done" then
				r, g, b = 0.55, 0.55, 0.55
			elseif step.where == "after" then
				r, g, b = 0.35, 0.8, 1
			end
			local item = step.item and step.item ~= step.name and (" (" .. step.item .. ")") or ""
			GameTooltip:AddLine(mark .. step.name .. item .. (STEP_WHEN[step.where] or ""), r, g, b)
		end
	end
	if quest.warning then
		GameTooltip:AddLine(ns.Clean(quest.warning), 1, 0.4, 0.3, true)
	end
	if quest.note then
		GameTooltip:AddLine(ns.Clean(quest.note), 0.7, 0.7, 0.7, true)
	end
	GameTooltip:AddLine(" ")
	if loggedQuest(row) then
		GameTooltip:AddLine("Click to open it in your quest log, Shift-click for the Dungeon Journal", 0.5, 0.5, 0.5)
	else
		GameTooltip:AddLine("Click to open it in the Dungeon Journal", 0.5, 0.5, 0.5)
	end
	GameTooltip:Show()
end

local function getRow(index)
	local row = rowPool[index]
	if row then
		return row
	end
	row = CreateFrame("Button", nil, child)
	row:SetPoint("RIGHT", child, "RIGHT", 0, 0)

	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	Skin.Hover(hover, 0.06)

	row.dot = row:CreateTexture(nil, "ARTWORK")
	row.dot:SetSize(10, 10)
	row.dot:SetTexture(CIRCLE)
	row.dot:SetPoint("TOPLEFT", 8, -8)

	row.name = Skin.Text(row, "ARTWORK", "GameFontHighlight")
	row.name:SetPoint("TOPLEFT", 26, -6)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)

	row.level = Skin.Text(row, "ARTWORK", "GameFontDisableSmall")
	row.level:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
	row.level:SetPoint("RIGHT", row, "RIGHT", -58, 0)
	row.level:SetJustifyH("LEFT")
	row.level:SetWordWrap(false)

	row.go = ns.CreateButton(row, "Go", 44, 20, function(self)
		ns.Guide.GoTo(self:GetParent().data)
	end, "Point a waypoint at this one, or open the map.")
	row.go:SetPoint("TOPRIGHT", -6, -4)

	row.text = Skin.Text(row, "ARTWORK", "GameFontHighlightSmall")
	row.text:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
	row.text:SetPoint("RIGHT", row, "RIGHT", -58, 0)
	row.text:SetJustifyH("LEFT")
	row.text:SetJustifyV("TOP")

	row:SetScript("OnEnter", rowTooltip)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	row:SetScript("OnClick", function(self)
		local data = self.data
		if not data then
			return
		end
		local logged = not IsShiftKeyDown() and loggedQuest(data)
		if logged and ns.Journal.OpenInQuestLog(logged) then
			return
		end
		if not ns.Journal.OpenQuest(pane.dungeonName, data.quest.id, data.step and data.step.id) then
			ns.Print("Couldn't open the Dungeon Journal on that quest.")
		end
	end)
	rowPool[index] = row
	return row
end

-- fill the header without stretching: trim FDJ's crop to the header's shape, a little above center
local function fitArt()
	local crop = header.crop
	local w, h = header.art:GetSize()
	if not crop or not w or not h or w <= 0 or h <= 0 then
		return
	end
	local l, r, t, b = crop[1], crop[2], crop[3], crop[4]
	local aspect = header.aspect or 1
	local span = (r - l) * aspect * h / w
	if span < b - t then
		t = t + ((b - t) - span) * 0.4
		b = t + span
	else
		local across = (b - t) * w / (h * aspect)
		l = l + ((r - l) - across) / 2
		r = l + across
	end
	header.art:SetTexCoord(l, r, t, b)
end

local function refreshArt(dungeon)
	local art, crop, aspect = ns.Art.ForDungeon(dungeon.name)
	local show = art ~= nil and ns.GetSettings().showArt
	if show and header.artKey ~= art then
		header.art:SetTexture(art)
		header.artKey, header.crop, header.aspect = art, crop, aspect
		fitArt()
	end
	header.art:SetShown(show)
	header.shade:SetShown(show)
end

local function refreshHeader(dungeon, result)
	refreshArt(dungeon)
	header.name:SetText(dungeon.name)
	local meta = "Level " .. (dungeon.levelText or "?")
	if dungeon.raid then
		meta = meta .. ", " .. ns.Journal.SizeText(dungeon)
	end
	if type(dungeon.location) == "string" and dungeon.location ~= "" then
		meta = meta .. "  \124\124  " .. dungeon.location
	end
	header.meta:SetText(ns.Clean(meta))

	local _, long, color = ns.Readiness.Describe(result)
	header.verdict:SetText(long)
	header.verdict:SetTextColor(color[1], color[2], color[3])
	header.dot:SetVertexColor(color[1], color[2], color[3])

	local bits = {}
	if result.turnin > 0 and result.verdict ~= "turnin" then
		bits[#bits + 1] = result.turnin .. " to turn in"
	end
	if result.have > 0 then
		bits[#bits + 1] = result.have .. " in your log"
	end
	if result.inside > 0 then
		bits[#bits + 1] = result.inside .. " picked up inside"
	end
	if result.low > 0 then
		bits[#bits + 1] = result.low .. " at a higher level"
	end
	if result.done > 0 then
		bits[#bits + 1] = result.done .. " done"
	end
	local viewing = ns.ViewingCharacter()
	local others = {}
	for _, snapshot in ipairs(ns.Characters.List()) do
		local isViewed = viewing and snapshot.key == viewing.key or (not viewing and ns.Characters.IsCurrent(snapshot.key))
		if not isViewed and ns.Readiness.Evaluate(dungeon, snapshot).verdict == "ready" then
			local r, g, b = ns.Characters.ClassColor(snapshot)
			others[#others + 1] = ns.ColorText(ns.Characters.Name(snapshot), { r, g, b })
		end
	end
	if #others > 0 then
		bits[#bits + 1] = "Also ready: " .. table.concat(others, ", ")
	end
	header.counts:SetText(table.concat(bits, "  \194\183  "))

	local guiding = ns.Guide.Active() == dungeon.name
	header.guide:SetText(guiding and "Stop Guide" or "Guide Me")
	header.guide:SetEnabled(guiding or (not viewing and (result.missing > 0 or result.turnin > 0 or (result.after or 0) > 0
		or (result.verdict == "ready" and ns.Journal.EntranceSpot(dungeon) ~= nil))))
	setPulsing(header.guide, guiding)
	header.entrance:SetEnabled(ns.Journal.EntranceSpot(dungeon) ~= nil)
	local trip = guiding and ns.Guide.Progress()
	header.skip:SetShown(guiding and not viewing and not ns.Guide.Paused())
	header.skip:SetEnabled(ns.Guide.CanSkip())
	header.undo:SetShown(trip and trip.skipped > 0 and not viewing or false)
	header.window:SetShown(guiding and not viewing and ns.GuideWindowClosed and ns.GuideWindowClosed() or false)
	-- the verdict stops short of whichever buttons are showing beside it
	header.verdict:ClearAllPoints()
	header.verdict:SetPoint("LEFT", header.dot, "RIGHT", 8, 0)
	local edge = (header.undo:IsShown() and header.undo) or (header.skip:IsShown() and header.skip) or nil
	if edge then
		header.verdict:SetPoint("RIGHT", edge, "LEFT", -8, 0)
	else
		header.verdict:SetPoint("RIGHT", header, "RIGHT", -10, 0)
	end
	header.verdict:SetWordWrap(false)
	header.counts:ClearAllPoints()
	header.counts:SetPoint("TOPLEFT", header.dot, "BOTTOMLEFT", 0, -8)
	header.counts:SetPoint("RIGHT", header.window:IsShown() and header.window or header, header.window:IsShown() and "LEFT" or "RIGHT",
		header.window:IsShown() and -8 or -10, 0)
	header.counts:SetWordWrap(false)

	local status = ""
	if viewing then
		local r, g, b = ns.Characters.ClassColor(viewing)
		status = "Showing " .. ns.ColorText(ns.Characters.Describe(viewing), { r, g, b })
			.. ", as of " .. ns.RelativeTime(viewing.updated) .. ". Guide Me is for the character you're playing."
	elseif guiding and ns.Guide.Paused() then
		status = "Guide paused while you're in " .. ns.Guide.PausedIn() .. ". It carries on when you come out."
	elseif guiding then
		local route = ns.Guide.Plan()
		local target = route and route.stops[1]
		if target then
			local _, backend = ns.Waypoints.Current()
			local distance = formatDistance(ns.Waypoints.Distance(target.spot))
			local trip = ""
			if route.refined and #route.stops > 1 then
				trip = "  \124\124  about " .. math.max(1, math.floor(route.total / 60 + 0.5)) .. " min trip"
			elseif ns.Route.Fetching() then
				trip = "  \124\124  working out travel times"
			end
			local progress = ns.Guide.Progress() or { index = 1, total = #route.stops }
			local title = target.arrive and (ns.Guide.ReadyForDoor() and ns.ColorText("You're ready! Next stop: the entrance itself", ns.COLORS.ready)
				or "Next stop: the entrance (the rest is skipped)") or target.title
			if progress.skipped and progress.skipped > 0 then
				title = title .. "  \124\124  " .. progress.skipped .. " skipped"
			end
			status = "|T" .. ns.Guide.StopIcon(target) .. ":14:14|t Stop " .. progress.index .. " of " .. progress.total .. ": " .. title
				.. ((not target.arrive and target.spot.label and ("  (" .. target.spot.label .. ")")) or "")
				.. (distance and ("  " .. distance) or "")
				.. trip
				.. (backend and ("  \124\124  via " .. ns.Waypoints.BackendLabel(backend)) or "  (no waypoint addon took it)")
		end
	end
	header.status:SetText(status)
	header.status:SetShown(status ~= "")
end

local toggleButton, emptyLine

-- "Show 3 quests not for this character": remembered across dungeons
function unavailableToggle()
	if toggleButton then
		return toggleButton
	end
	toggleButton = CreateFrame("Button", nil, child)
	toggleButton:SetHeight(20)
	toggleButton.text = Skin.Text(toggleButton, "ARTWORK", "GameFontHighlightSmall")
	toggleButton.text:SetPoint("LEFT", 4, 0)
	toggleButton.text:SetTextColor(ns.COLORS.inside[1], ns.COLORS.inside[2], ns.COLORS.inside[3])
	local hover = toggleButton:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	Skin.Hover(hover, 0.08)
	toggleButton:SetScript("OnClick", function()
		local settings = ns.GetSettings()
		settings.showUnavailable = not settings.showUnavailable
		ns.RefreshAll()
	end)
	ns.AttachHookTooltip(toggleButton, "Quests here that this character can't do (another faction or class, a profession, "
		.. "a race, or not in the game right now), each with the reason. They never count toward the verdict.")
	emptyLine = ns.CreateLabel(child, "No quests here for this character.", "GameFontDisableSmall")
	emptyLine:Hide()
	return toggleButton
end

function drawRow(row, data, y, width)
	row.data = data
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", 0, y)
	row:SetPoint("RIGHT", child, "RIGHT", 0, 0)
	local color = ns.COLORS[STATE_COLOR[data.state]] or ns.COLORS.locked
	row.dot:SetVertexColor(color[1], color[2], color[3])
	row.name:SetText(data.name)
	row.name:SetWidth(0)
	local nameWidth = row.name.GetUnboundedStringWidth and row.name:GetUnboundedStringWidth() or row.name:GetStringWidth()
	row.name:SetWidth(math.min(nameWidth + 2, math.max(60, width - 150)))
	local faded = data.state == "done" or data.state == "dungeondone" or data.state == "low" or data.state == "unavailable"
	row.name:SetAlpha(faded and 0.55 or 1)
	local stopNumber = data.state ~= "done" and data.state ~= "unavailable" and not ns.ViewingCharacter()
		and ns.Guide.StopNumber(data.quest.id)
	row.level:SetText((data.quest.level and ("Lv " .. data.quest.level) or "")
		.. (data.state ~= "unavailable" and classTag(data) or "")
		.. chainTag(data)
		.. (data.attunement and ns.ColorText("   attunement", ns.COLORS.inside) or "")
		.. (stopNumber and ns.ColorText("   stop " .. stopNumber, ns.COLORS.inside) or ""))
	row.text:SetWidth(math.max(60, width - 84))
	row.text:SetText(data.text or "")
	row.text:SetTextColor(color[1], color[2], color[3], faded and 0.7 or 1)
	local goable = data.state == "missing" or data.state == "turnin" or data.state == "after"
	row.go:SetShown(goable and (data.target ~= nil or (data.questWaypoint ~= nil and not ns.ViewingCharacter())))
	local height = 6 + row.name:GetStringHeight() + 3 + row.text:GetStringHeight() + 8
	row:SetHeight(height)
	row:Show()
	return height
end

function ns.RefreshDungeonDetail()
	if not pane then
		return
	end
	local dungeon = ns.SelectedDungeon()
	if not dungeon then
		header:Hide()
		scroll:Hide()
		pane.empty:SetText(ns.selectedDungeon == false and "Nothing open: nothing on the left fits." or "Pick a dungeon or raid on the left.")
		pane.empty:Show()
		return
	end
	header:Show()
	scroll:Show()
	pane.empty:Hide()
	pane.dungeonName = dungeon.name

	local result = ns.Readiness.Evaluate(dungeon, ns.ViewingCharacter())
	refreshHeader(dungeon, result)

	local width = child:GetWidth()
	local y, rowIndex, headerIndex = -4, 0, 0
	local showDone = ns.GetSettings().showDone
	for _, group in ipairs(GROUPS) do
		local list = {}
		for _, row in ipairs(result.rows) do
			if group.states[row.state] then
				list[#list + 1] = row
			end
		end
		if #list > 0 and (group.key ~= "done" or showDone) then
			headerIndex = headerIndex + 1
			local fs = getHeader(headerIndex)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", 6, y)
			fs:SetText(group.title .. "  (" .. #list .. ")")
			if not Skin.Section(fs) then
				fs:SetTextColor(1, 0.82, 0)
			end
			fs:Show()
			y = y - 20
			for _, data in ipairs(list) do
				rowIndex = rowIndex + 1
				y = y - drawRow(getRow(rowIndex), data, y, width)
			end
			y = y - 8
		end
	end

	-- quests for other characters: a line to open them, then each with why it isn't for this one
	local others = result.unavailable or {}
	pane.noQuests:Hide()
	local toggle = unavailableToggle()
	if #others > 0 then
		local open = ns.GetSettings().showUnavailable
		if rowIndex == 0 then
			emptyLine:ClearAllPoints()
			emptyLine:SetPoint("TOPLEFT", 10, y - 4)
			emptyLine:Show()
			y = y - 24
		else
			emptyLine:Hide()
		end
		toggle:ClearAllPoints()
		toggle:SetPoint("TOPLEFT", 6, y)
		toggle.text:SetText((open and "Hide " or "Show ") .. #others .. (#others == 1 and " quest" or " quests")
			.. " not for this character")
		toggle:SetWidth(toggle.text:GetStringWidth() + 16)
		toggle:Show()
		y = y - 24
		if open then
			for _, entry in ipairs(others) do
				rowIndex = rowIndex + 1
				y = y - drawRow(getRow(rowIndex), { quest = entry.quest, name = entry.quest.name, text = entry.reason,
					state = "unavailable" }, y, width)
			end
		end
	else
		toggle:Hide()
		emptyLine:Hide()
		pane.noQuests:SetShown(rowIndex == 0)
	end
	for i = rowIndex + 1, #rowPool do
		rowPool[i]:Hide()
	end
	for i = headerIndex + 1, #headerPool do
		headerPool[i]:Hide()
	end
	child:SetHeight(math.max(1, -y))
end

local function buildHeader(parent)
	header = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	header:SetPoint("TOPLEFT", 4, -2)
	header:SetPoint("TOPRIGHT", 0, -2)
	header:SetHeight(118)
	ns.ApplyPanelBackdrop(header, 0.4)

	-- on the art host: EUI strips textures sitting on a skinned panel
	local host = Skin.CreateArtHost(header)
	local inset = Skin.IsActive() and 1 or 3
	header.art = host:CreateTexture(nil, "BACKGROUND", nil, 2)
	header.art:SetPoint("TOPLEFT", inset, -inset)
	header.art:SetPoint("BOTTOMRIGHT", -inset, inset)
	header.art:Hide()
	header.shade = host:CreateTexture(nil, "BACKGROUND", nil, 3)
	header.shade:SetAllPoints(header.art)
	header.shade:SetColorTexture(1, 1, 1, 1)
	local ok = CreateColor and pcall(header.shade.SetGradient, header.shade, "HORIZONTAL",
		CreateColor(0, 0, 0, 0.88), CreateColor(0, 0, 0, 0.4))
	if not ok then
		header.shade:SetColorTexture(0, 0, 0, 0.65)
	end
	header.shade:Hide()
	header:SetScript("OnSizeChanged", fitArt)

	header.name = Skin.Text(header, "ARTWORK", "GameFontNormalLarge")
	header.name:SetPoint("TOPLEFT", 12, -10)
	header.name:SetJustifyH("LEFT")
	Skin.Heading(header.name)

	header.meta = Skin.Text(header, "ARTWORK", "GameFontDisableSmall")
	header.meta:SetPoint("TOPLEFT", header.name, "BOTTOMLEFT", 0, -4)
	header.meta:SetPoint("RIGHT", -12, 0)
	header.meta:SetJustifyH("LEFT")
	header.meta:SetWordWrap(false)

	-- its own frame above the art: the skins strip textures sitting on the panel itself
	local front = CreateFrame("Frame", nil, header)
	front:SetAllPoints(header)
	front:SetFrameLevel(math.max(header:GetFrameLevel(), host:GetFrameLevel()) + 2)
	header.dot = front:CreateTexture(nil, "OVERLAY")
	header.dot:SetSize(14, 14)
	header.dot:SetTexture(CIRCLE)
	header.dot:SetPoint("TOPLEFT", header.meta, "BOTTOMLEFT", 0, -12)

	header.verdict = Skin.Text(header, "ARTWORK", "GameFontNormalLarge")
	header.verdict:SetPoint("LEFT", header.dot, "RIGHT", 8, 0)
	header.verdict:SetJustifyH("LEFT")

	header.counts = Skin.Text(header, "ARTWORK", "GameFontHighlightSmall")
	header.counts:SetPoint("TOPLEFT", header.dot, "BOTTOMLEFT", 0, -8)
	header.counts:SetJustifyH("LEFT")
	header.counts:SetTextColor(0.8, 0.8, 0.8)

	header.guide = ns.CreateButton(header, "Guide Me", 100, 22, function()
		local dungeon = ns.SelectedDungeon()
		if not dungeon then
			return
		end
		if ns.Guide.Active() == dungeon.name then
			ns.Guide.Stop()
		else
			ns.Guide.Start(dungeon)
		end
	end, "Plans the trip to every quest you still need here, chains included, in the quickest order, then to the entrance. After the run, the turn-ins. "
		.. "With Shortest Path Forever the order uses real travel times (flights, boats, portals) and its tracker shows every stop. "
		.. "Moves on by itself as you pick them up. Uses Shortest Path Forever, TomTom or the game's waypoint (Options).")
	header.guide:SetPoint("TOPRIGHT", -10, -10)
	ns.RegisterTourTarget("dungeons.guide", header.guide)

	header.skip = ns.CreateButton(header, "Skip stop", 100, 22, function()
		ns.Guide.SkipNext()
	end, "Leaves the next stop's quest out of this trip (its later steps and turn-in too) and moves on. "
		.. "The dungeon still counts it as missing. Undo skip brings it back.")
	header.skip:SetPoint("TOPRIGHT", header.guide, "BOTTOMRIGHT", 0, -4)
	header.skip:Hide()
	ns.RegisterTourTarget("dungeons.skip", header.skip)
	header.undo = ns.CreateButton(header, "Undo skip", 90, 22, function()
		ns.Guide.UndoSkips()
	end, "Puts every quest you skipped this trip back in.")
	header.undo:SetPoint("RIGHT", header.skip, "LEFT", -6, 0)
	header.undo:Hide()
	header.window = ns.CreateButton(header, "Show Mini Panel", 130, 22, function()
		ns.ShowGuideWindow()
	end, "Brings back the Mini Panel with the next stop.")
	header.window:SetPoint("TOPRIGHT", header.skip, "BOTTOMRIGHT", 0, -4)
	header.window:Hide()
	ns.RegisterTourTarget("dungeons.verdict", header)

	header.entrance = ns.CreateButton(header, "Entrance", 80, 22, function()
		local dungeon = ns.SelectedDungeon()
		local door = dungeon and ns.Journal.EntranceSpot(dungeon)
		if door and not ns.Waypoints.Set(door, dungeon.name .. " entrance") then
			ns.Waypoints.OpenMap(door)
		end
	end, "A waypoint to the entrance.")
	header.entrance:SetPoint("RIGHT", header.guide, "LEFT", -6, 0)

	header.journal = ns.CreateButton(header, "Journal", 70, 22, function()
		local dungeon = ns.SelectedDungeon()
		local frame = _G.ForeverDungeonJournalFrame
		if dungeon and frame then
			frame:Show()
			local first = dungeon.page.quests and dungeon.page.quests[1]
			if first then
				ns.Journal.OpenQuest(dungeon.name, first.id)
			end
		end
	end, "Open it in ForeverDungeonJournal.")
	header.journal:SetPoint("RIGHT", header.entrance, "LEFT", -6, 0)
	header.name:SetPoint("RIGHT", header.journal, "LEFT", -8, 0)
	header.name:SetWordWrap(false)

	header.status = Skin.Text(header, "ARTWORK", "GameFontHighlightSmall")
	header.status:SetPoint("BOTTOMLEFT", 12, 8)
	header.status:SetPoint("RIGHT", -12, 0)
	header.status:SetJustifyH("LEFT")
	header.status:SetWordWrap(false)
	header.status:SetTextColor(ns.COLORS.inside[1], ns.COLORS.inside[2], ns.COLORS.inside[3])
end

function ns.BuildDungeonDetail(parent)
	pane = parent
	buildHeader(parent)

	local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	box:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -6)
	box:SetPoint("BOTTOMRIGHT", 0, 0)
	ns.ApplyPanelBackdrop(box, 0.4)
	ns.RegisterTourTarget("dungeons.quests", box)

	scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 4, -4)
	scroll:SetPoint("BOTTOMRIGHT", -26, 4)
	ns.SetGentleScroll(scroll)
	Skin.ScrollBar(scroll)
	child = CreateFrame("Frame", nil, scroll)
	child:SetSize(1, 1)
	scroll:SetScrollChild(child)
	scroll:SetScript("OnSizeChanged", function(_, width)
		child:SetWidth(width)
		ns.RefreshAll()
	end)

	parent.empty = ns.CreateLabel(parent, "Pick a dungeon or raid on the left.", "GameFontDisable")
	parent.empty:SetPoint("CENTER")
	parent.empty:Hide()

	parent.noQuests = ns.CreateLabel(box, "No quests here for your character.", "GameFontDisableSmall")
	parent.noQuests:SetPoint("TOP", 0, -20)
	parent.noQuests:Hide()
end
