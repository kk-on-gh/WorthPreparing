local ns = WorthPreparing
local Skin = ns.Skin

-- by block key ("wp:0.2.2", "loot:0.1"); each add-on's newest block starts open
local expanded = {}
-- by add-on: its newest block opened the first time it's shown
local expandedInit = {}
local scroll, scrollChild, notesLabel
local pool = {}
local used = 0
local headerPool = {}
local headersUsed = 0

-- "0.4-beta2" sits between 0.3.x and 0.4
local function isNewerVersion(a, b)
	local baseA, betaA = tostring(a):match("^([^-]*)%-?beta(%d+)$")
	local baseB, betaB = tostring(b):match("^([^-]*)%-?beta(%d+)$")
	baseA, baseB = baseA or tostring(a), baseB or tostring(b)
	local partsA, partsB = {}, {}
	for n in baseA:gmatch("%d+") do partsA[#partsA + 1] = tonumber(n) end
	for n in baseB:gmatch("%d+") do partsB[#partsB + 1] = tonumber(n) end
	for i = 1, math.max(#partsA, #partsB) do
		local x, y = partsA[i] or 0, partsB[i] or 0
		if x ~= y then
			return x > y
		end
	end
	if betaA == betaB then
		return false
	end
	return betaB ~= nil and (betaA == nil or tonumber(betaA) > tonumber(betaB))
end

-- Worth Preparing's releases and each add-on's (UI/API.lua RegisterChangelog), one list: unreleased first,
-- then newest first by date. Each block: entry, key, label ("" or "Loot "), tour id, its own position
local function blocks()
	local list = {}
	local function add(entries, id, label, tourPrefix, updatedFrom)
		for i, entry in ipairs(entries) do
			list[#list + 1] = {
				entry = entry, key = id .. ":" .. entry.version, label = label, own = i, owner = id,
				tour = tourPrefix .. entry.version, from = updatedFrom, order = #list + 1,
			}
		end
	end
	add(ns.CHANGELOG, "wp", "", "v", ns.UpdatedFromVersion)
	for _, spec in ipairs(ns.pluginChangelogs or {}) do
		add(spec.entries, spec.id, spec.label .. " ", spec.id .. ":v", ns.PluginUpdatedFrom and ns.PluginUpdatedFrom[spec.id])
	end
	table.sort(list, function(a, b)
		local ua, ub = not a.entry.shipped, not b.entry.shipped
		if ua ~= ub then
			return ua
		end
		local da, db = a.entry.date or "", b.entry.date or ""
		if da ~= db then
			return da > db
		end
		return a.order < b.order
	end)
	return list
end

-- Worth Preparing, then each add-on with patch notes: { id, name }
local function owners()
	local list = { { id = "wp", name = "Worth Preparing" } }
	for _, spec in ipairs(ns.pluginChangelogs or {}) do
		list[#list + 1] = { id = spec.id, name = spec.label }
	end
	return list
end

local function seenKey(tour)
	return tour:match("^v(.+)$") or tour
end

-- something new to you: a version newer than you had before updating, or a tour you haven't seen
local FEATURE_TOUR_VERSIONS = 3
local viewed = {} -- add-ons whose notes you've had open this session
local function hasNews(id)
	for _, block in ipairs(blocks()) do
		if block.owner == id then
			if not viewed[id] and block.from and isNewerVersion(block.entry.version, block.from) then
				return true
			end
			if block.own <= FEATURE_TOUR_VERSIONS and ns.TOURS and ns.TOURS[block.tour]
				and not ns.WasFeatureTourSeen(seenKey(block.tour)) then
				return true
			end
		end
	end
	return false
end

-- whose notes show: the newest add-on with news, else what you picked, else Worth Preparing
local selected
local function pickSelected()
	for _, block in ipairs(blocks()) do
		if hasNews(block.owner) then
			selected = block.owner
			return
		end
	end
	local known = false
	for _, owner in ipairs(owners()) do
		if owner.id == selected then
			known = true
		end
	end
	if not known then
		selected = "wp"
	end
end

local function expandMissedVersions()
	for _, block in ipairs(blocks()) do
		if block.from and isNewerVersion(block.entry.version, block.from) then
			expanded[block.key] = true
		end
	end
end

local function getString(template)
	used = used + 1
	local fs = pool[used]
	if not fs then
		fs = Skin.Text(scrollChild, "ARTWORK", template)
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(true)
		pool[used] = fs
	end
	Skin.SetFont(fs, template)
	fs:SetTextColor(1, 1, 1)
	fs:ClearAllPoints()
	fs:Show()
	return fs
end

-- a "what's new" tour (ns.TOURS["v<version>"]) gets a button in the row above the notes, for the selected
-- add-on's newest three versions only: older tours point at UI that may have moved since
local tourRow, tourRowLabel
local tourButtons = {}
-- glows from first sight until hovered
local glowing = {}

local function addGlow(button)
	local ok, glow = pcall(CreateFrame, "Frame", nil, button, "GlowBoxTemplate")
	if not ok then
		return nil
	end
	for _, key in ipairs({ "BG", "ShadowTopLeft", "ShadowTopRight", "ShadowBottomLeft", "ShadowBottomRight",
		"ShadowTop", "ShadowBottom", "ShadowLeft", "ShadowRight" }) do
		if glow[key] then
			glow[key]:Hide()
		end
	end
	glow:SetPoint("TOPLEFT", -3, 3)
	glow:SetPoint("BOTTOMRIGHT", 3, -3)
	glow:EnableMouse(false)
	local pulse = glow:CreateAnimationGroup()
	pulse:SetLooping("BOUNCE")
	local fade = pulse:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0.25)
	fade:SetDuration(0.9)
	pulse:Play()
	return glow
end

-- tour: its id ("v0.2", "loot:v0.1"), name: what the button says it's about ("0.2", "Loot 0.1").
-- Worth Preparing's own keep their old seen-keys (the bare version)
local function getTourButton(tour, name, visible)
	local key = seenKey(tour)
	local button = tourButtons[tour]
	if not button then
		button = CreateFrame("Button", nil, tourRow, "UIPanelButtonTemplate")
		button:SetText(name)
		local fs = button:GetFontString()
		button:SetSize(math.max(56, (fs and tonumber(fs:GetStringWidth()) or 40) + 26), 20)
		button:SetScript("OnClick", function() ns.StartTour(tour) end)
		Skin.Button(button)
		button:HookScript("OnEnter", function(self)
			glowing[tour] = nil
			if self.glow then
				self.glow:Hide()
			end
		end)
		tourButtons[tour] = button
	end
	-- seen once you could actually see it, not when the tab was laid out out of sight
	if not ns.WasFeatureTourSeen(key) then
		glowing[tour] = true
		if visible then
			ns.MarkFeatureTourSeen(key)
		end
	end
	if glowing[tour] and not button.glow then
		button.glow = addGlow(button)
	end
	if button.glow then
		button.glow:SetShown(glowing[tour] == true)
	end
	button:ClearAllPoints()
	button:Show()
	return button
end

local function getHeader()
	headersUsed = headersUsed + 1
	local header = headerPool[headersUsed]
	if not header then
		header = CreateFrame("Button", nil, scrollChild)
		header:SetHeight(20)
		header.text = Skin.Text(header, "ARTWORK", "GameFontNormal")
		header.text:SetPoint("LEFT", 4, 0)
		Skin.Heading(header.text)
		local hl = header:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		Skin.Hover(hl, 0.08)
		headerPool[headersUsed] = header
	end
	header:ClearAllPoints()
	header:Show()
	return header
end

-- the add-on picker over the notes: a glow on one with something new to you
local selectorButtons = {}
local reselect = true
local layout

-- news only comes with a login, so the first time the tab is on screen picks; after that it stays on yours.
-- Out of sight it only needs a placeholder
local function pickSelectedOnce(visible)
	if visible and reselect then
		reselect = false
		pickSelected()
	elseif not selected then
		pickSelected()
	end
end

local function updateSelector()
	for _, owner in ipairs(owners()) do
		local button = selectorButtons[owner.id]
		if button then
			local on = owner.id == selected
			button:SetText(on and ns.ColorText(owner.name, { Skin.AccentColor() }) or owner.name)
			local news = not on and hasNews(owner.id)
			if news and not button.glow then
				button.glow = addGlow(button)
			end
			if button.glow then
				button.glow:SetShown(news)
			end
		end
	end
end

local function buildSelector(parent)
	local list = owners()
	if #list < 2 then
		return
	end
	local prev
	for _, owner in ipairs(list) do
		local id = owner.id
		local button = ns.CreateButton(parent, owner.name, 80, 20, function()
			selected = id
			scroll:SetVerticalScroll(0)
			layout()
		end, "Patch notes for " .. (id == "wp" and owner.name or ("Worth Preparing: " .. owner.name)) .. ".")
		local fs = button:GetFontString()
		button:SetWidth(math.max(60, (fs and tonumber(fs:GetStringWidth()) or 50) + 24))
		button:SetPoint("LEFT", prev or notesLabel, "RIGHT", prev and 6 or 14, 0)
		selectorButtons[id] = button
		prev = button
	end
end

-- the selected add-on's tours, newest first, in the row over the notes; no row without one
local tourRowShown
local function layoutTours(list, visible)
	local prev
	for _, block in ipairs(list) do
		if block.own <= FEATURE_TOUR_VERSIONS and ns.TOURS and ns.TOURS[block.tour] then
			local button = getTourButton(block.tour, block.entry.version, visible)
			button:SetPoint("LEFT", prev or tourRowLabel, "RIGHT", prev and 6 or 8, 0)
			prev = button
		end
	end
	local shown = prev ~= nil
	tourRow:SetShown(shown)
	if shown ~= tourRowShown then
		tourRowShown = shown
		local top = shown and tourRow or notesLabel
		scroll:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -6)
	end
end

function layout()
	used, headersUsed = 0, 0
	for _, button in pairs(tourButtons) do
		button:Hide()
	end
	local width = math.max(200, scroll:GetWidth())
	scrollChild:SetWidth(width)
	local y = -4

	local visible = scroll:IsVisible()
	pickSelectedOnce(visible)
	if visible then
		viewed[selected] = true
	end
	local list = {}
	for _, block in ipairs(blocks()) do
		if block.owner == selected then
			list[#list + 1] = block
		end
	end
	layoutTours(list, visible)
	if not expandedInit[selected] and list[1] then
		for _, block in ipairs(list) do
			if block.own == 1 then
				expanded[block.key] = true
			end
		end
		expandedInit[selected] = true
	end
	updateSelector()
	for _, block in ipairs(list) do
		local entry, key = block.entry, block.key
		local header = getHeader()
		header:SetPoint("TOPLEFT", 0, y)
		header:SetPoint("RIGHT", scrollChild, "RIGHT", -4, 0)
		local tag = entry.shipped and "" or (entry.beta and ("  |cffffb84d(beta " .. entry.beta .. ")|r") or "  |cffff6060(unreleased)|r")
		header.text:SetText((expanded[key] and "[-] " or "[+] ") .. "v" .. entry.version
			.. ((entry.date or "") ~= "" and (" - " .. entry.date) or "") .. tag)
		header:SetScript("OnClick", function()
			expanded[key] = not expanded[key]
			layout()
		end)
		y = y - 22

		if expanded[key] then
			for _, paragraph in ipairs(entry.intro or {}) do
				local fs = getString("GameFontHighlightSmall")
				fs:SetPoint("TOPLEFT", 16, y)
				fs:SetWidth(width - 32)
				fs:SetText(paragraph)
				y = y - fs:GetStringHeight() - 8
			end
			for _, section in ipairs(entry.sections) do
				local label = getString("GameFontNormalSmall")
				label:SetPoint("TOPLEFT", 16, y)
				label:SetWidth(width - 32)
				label:SetTextColor(Skin.AccentColor())
				label:SetText(section.heading)
				y = y - 16
				for _, item in ipairs(section.items) do
					local fs = getString("GameFontHighlightSmall")
					fs:SetPoint("TOPLEFT", 26, y)
					fs:SetWidth(width - 42)
					fs:SetText("- " .. item)
					y = y - fs:GetStringHeight() - 6
				end
				y = y - 6
			end
		end
		y = y - 6
	end

	for i = used + 1, #pool do
		pool[i]:Hide()
	end
	for i = headersUsed + 1, #headerPool do
		headerPool[i]:Hide()
	end
	scrollChild:SetHeight(-y + 10)
end

local function sectionLabel(parent, text, size)
	local label = Skin.Text(parent, "ARTWORK", "GameFontNormalSmall")
	label:SetText(text)
	local font, _, flags = label:GetFont()
	label:SetFont(font, size, flags)
	Skin.Heading(label)
	return label
end

-- add-ons built on Worth Preparing, listed whether installed or not; soon: not out yet, no link
local COMPANIONS = {
	{
		addon = "WorthPreparing_Loot",
		name = "Worth Preparing: Loot",
		text = "What every dungeon's bosses, rares, trash and quests give, a wishlist, and the next boss's loot inside.",
		url = "https://www.curseforge.com/wow/addons/worth-preparing-loot",
	},
	{
		addon = "WorthPreparing_Runs",
		name = "Worth Preparing: Runs",
		text = "A timeline of each dungeon run in a Runs tab, with XP, gold, kills and your group's damage and healing, and live run stats in the Mini Panel.",
		soon = true,
	},
}

local function addonCall(fname, ...)
	local fn = (C_AddOns and C_AddOns[fname]) or _G[fname]
	if not fn then
		return nil
	end
	local ok, a, b, c, d, e = pcall(fn, ...)
	if ok then
		return a, b, c, d, e
	end
end

local function plainText(text)
	return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- "Installed (0.1.2)", "Installed, turned off", "Installed, but it didn't load" or "Not installed"
local function companionStatus(addon)
	if addonCall("IsAddOnLoaded", addon) then
		local v = addonCall("GetAddOnMetadata", addon, "Version")
		return true, v and ("Installed (" .. v .. ")") or "Installed"
	end
	if addonCall("DoesAddOnExist", addon) == false then
		return false, "Not installed"
	end
	local name, _, _, _, reason = addonCall("GetAddOnInfo", addon)
	if not name or reason == "MISSING" then
		return false, "Not installed"
	end
	return true, reason == "DISABLED" and "Installed, turned off" or "Installed, but it didn't load"
end

-- ours first, then anyone else's that registered something with the API
local function companionList()
	local list, seen = {}, { [ns.name] = true }
	for _, c in ipairs(COMPANIONS) do
		seen[c.addon] = true
		list[#list + 1] = c
	end
	for _, group in ipairs({ ns.pluginTabs, ns.pluginOptions, ns.pluginChangelogs, ns.guidePanels }) do
		for _, spec in ipairs(group or {}) do
			local addon = spec.addon
			if type(addon) == "string" and not seen[addon] then
				seen[addon] = true
				list[#list + 1] = {
					addon = addon,
					name = plainText(addonCall("GetAddOnMetadata", addon, "Title") or addon),
					text = plainText(addonCall("GetAddOnMetadata", addon, "Notes")),
				}
			end
		end
	end
	return list
end

-- a read-only edit box, so the value can be selected and copied
local function copyBox(parent, value, height)
	local measure = Skin.Text(parent, "ARTWORK", "GameFontHighlightSmall")
	measure:SetText(value)
	local width = math.ceil(measure:GetStringWidth()) + 4
	measure:Hide()
	local box = CreateFrame("EditBox", nil, parent)
	Skin.SetFont(box, "GameFontHighlightSmall")
	box:SetAutoFocus(false)
	box:SetJustifyH("RIGHT")
	box:SetSize(width, height)
	box:SetText(value)
	box:SetCursorPosition(0)
	box:SetScript("OnTextChanged", function(self, userInput)
		if userInput then
			self:SetText(value)
			self:HighlightText()
		end
	end)
	box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
	box:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
	box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	ns.AttachTooltip(box, "Click, then Ctrl+C to copy.")
	return box
end

-- one line each: name, then whether you have it (or where to get it); hover for what it does
local function buildCompanions(parent, anchor, size)
	local list = companionList()
	if #list == 0 then
		return anchor
	end
	local label = sectionLabel(parent, "Add-ons for Worth Preparing", size)
	label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -14)
	ns.RegisterTourTarget("about.addons", label)
	local prev = label
	for i, c in ipairs(list) do
		local row = CreateFrame("Frame", nil, parent)
		row:SetHeight(16)
		row:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, i == 1 and -6 or -3)
		local name = Skin.Text(row, "ARTWORK", "GameFontNormalSmall")
		name:SetPoint("LEFT", 0, 0)
		name:SetText(c.name)
		local installed, status = companionStatus(c.addon)
		if not installed and c.soon then
			status = "Coming soon"
		end
		local text = Skin.Text(row, "ARTWORK", installed and "GameFontHighlightSmall" or "GameFontDisableSmall")
		text:SetPoint("LEFT", name, "RIGHT", 10, 0)
		local width = math.ceil(name:GetStringWidth()) + 10
		if not installed and c.url then
			text:SetText(status .. ", get it at")
			local link = copyBox(row, c.url, 16)
			link:SetPoint("LEFT", text, "RIGHT", 6, 0)
			width = width + math.ceil(text:GetStringWidth()) + 6 + link:GetWidth()
		else
			text:SetText(status)
			width = width + math.ceil(text:GetStringWidth())
		end
		-- the hover covers the line's text, not the empty space after it
		row:SetWidth(width)
		if row.SetMouseMotionEnabled then
			row:SetMouseMotionEnabled(true)
		else
			row:EnableMouse(true)
		end
		if c.text and c.text ~= "" then
			ns.AttachTooltip(row, c.name .. "\n\n" .. c.text)
		end
		prev = row
	end
	return prev
end

function ns.BuildAboutPanel(parent)
	local PAD = 20
	expandMissedVersions()

	local header = CreateFrame("Frame", nil, parent)
	header:SetPoint("TOPLEFT", PAD, -PAD)
	header:SetPoint("TOPRIGHT", -PAD, -PAD)
	header:SetHeight(94)

	local logo = header:CreateTexture(nil, "ARTWORK")
	logo:SetSize(56, 56)
	logo:SetPoint("TOPLEFT", 0, 0)
	logo:SetTexture(ns.PORTRAIT)

	local title = Skin.Text(header, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 14, -2)
	title:SetText("Worth Preparing")
	Skin.Heading(title)
	local titleFont, titleSize, titleFlags = title:GetFont()
	titleSize = titleSize + 2
	title:SetFont(titleFont, titleSize, titleFlags)

	local version = Skin.Text(header, "ARTWORK", "GameFontHighlightSmall")
	version:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
	-- with any add-ons that contribute here: "Version 0.2.2  |  Loot 0.1"
	local versions = { "Version " .. tostring(ns.GetAddonVersion()) }
	local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	for _, spec in ipairs(ns.pluginChangelogs or {}) do
		local v = meta and spec.addon and meta(spec.addon, "Version")
		if v then
			versions[#versions + 1] = spec.label .. " " .. v
		end
	end
	version:SetText(table.concat(versions, "  \124\124  "))

	local patchCheck = ns.CreateSmallCheckbox(header, 24, ns.GetSettings().showPatchNotesOnUpdate,
		function(checked) ns.GetSettings().showPatchNotesOnUpdate = checked end)
	patchCheck:SetPoint("TOPLEFT", version, "BOTTOMLEFT", -4, -4)
	local patchCheckLabel = Skin.Text(header, "ARTWORK", "GameFontHighlightSmall")
	patchCheckLabel:SetPoint("LEFT", patchCheck, "RIGHT", 2, 0)
	patchCheckLabel:SetText("Show patch notes for new versions")
	ns.AttachTooltip(patchCheck, "Opens this tab once after Worth Preparing, or an add-on of its like Worth Preparing: Loot, updates to a new version.")

	local tourButton = ns.CreateButton(header, "Take the Tour", 120, 20, function() ns.StartTour("basics") end,
		"A quick walk through the basics, about a minute.")
	tourButton:SetPoint("LEFT", patchCheckLabel, "RIGHT", 16, 0)
	ns.RegisterTourTarget("about.tours", tourButton)

	local welcome = Skin.Text(header, "ARTWORK", "GameFontHighlight")
	welcome:SetPoint("TOPLEFT", logo, "BOTTOMLEFT", 0, -12)
	welcome:SetPoint("RIGHT", header, "RIGHT", 0, 0)
	welcome:SetJustifyH("LEFT")
	welcome:SetWordWrap(true)
	welcome:SetSpacing(3)
	welcome:SetText("Thank you so much for trying Worth Preparing!\n"
		.. "Pick a dungeon or raid to see if you're ready to go in, and if you're not, Guide Me takes you to everything you're missing.\n"
		.. "Please feel very free to share any feedback, bug reports, feature requests, etc with me, I'd love to hear from you.")

	local companions = buildCompanions(header, welcome, titleSize - 2)

	local patchNotesLabel = sectionLabel(header, "Patch Notes", titleSize - 2)
	patchNotesLabel:SetPoint("TOPLEFT", companions, "BOTTOMLEFT", 0, -14)
	notesLabel = patchNotesLabel
	buildSelector(header)

	tourRow = CreateFrame("Frame", nil, parent)
	tourRow:SetPoint("TOPLEFT", patchNotesLabel, "BOTTOMLEFT", 0, -8)
	tourRow:SetPoint("RIGHT", parent, "RIGHT", -PAD, 0)
	tourRow:SetHeight(22)
	tourRowLabel = Skin.Text(tourRow, "ARTWORK", "GameFontHighlightSmall")
	tourRowLabel:SetPoint("LEFT", 0, 0)
	tourRowLabel:SetText("Tour what's new in")

	-- values are read-only edit boxes so they can be selected and copied
	local contactHeading = Skin.Text(header, "ARTWORK", "GameFontNormalSmall")
	contactHeading:SetPoint("TOPRIGHT", 0, -2)
	contactHeading:SetJustifyH("RIGHT")
	contactHeading:SetText("For feedback, bug reports, feature requests, etc:")

	local lineHeight = math.ceil(contactHeading:GetStringHeight())

	local function addContactLine(anchor, label, value)
		local valueBox = copyBox(header, value, lineHeight)
		valueBox:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -3)

		local labelText = Skin.Text(header, "ARTWORK", "GameFontNormalSmall")
		labelText:SetPoint("RIGHT", valueBox, "LEFT", -4, 0)
		labelText:SetText(label)
		return valueBox
	end

	local emailBox = addContactLine(contactHeading, "Email:", "worthpreparing.labrador815@passinbox.com")
	addContactLine(emailBox, "Discord:", "maliceftw")

	scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
	ns.SetGentleScroll(scroll)
	Skin.ScrollBar(scroll)
	scroll:SetPoint("TOPLEFT", patchNotesLabel, "BOTTOMLEFT", 0, -6)
	scroll:SetPoint("BOTTOMRIGHT", -(PAD + 22), PAD)
	tourRowShown = false

	scrollChild = CreateFrame("Frame", nil, scroll)
	scrollChild:SetSize(600, 1)
	scroll:SetScrollChild(scrollChild)

	local lastWidth
	scroll:SetScript("OnSizeChanged", function(_, width)
		width = math.floor(width)
		if width > 100 and width ~= lastWidth then
			lastWidth = width
			layout()
		end
	end)
	parent:HookScript("OnShow", function()
		expandMissedVersions()
		patchCheck:SetChecked(ns.GetSettings().showPatchNotesOnUpdate)
		if scroll:GetWidth() > 100 then
			layout()
		end
	end)
end
