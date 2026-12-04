local ns = WorthPreparing
local Skin = ns.Skin

-- by block key ("wp:0.2.2", "loot:0.1"); each add-on's newest block starts open
local expanded = {}
local expandedInit = false
local scroll, scrollChild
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
				entry = entry, key = id .. ":" .. entry.version, label = label, own = i,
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

-- a "what's new" tour (ns.TOURS["v<version>"]) gets a button in its section, for the
-- newest three versions only: older tours point at UI that may have moved since
local FEATURE_TOUR_VERSIONS = 3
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
local function getTourButton(tour, name)
	local seenKey = tour:match("^v(.+)$") or tour
	local button = tourButtons[tour]
	if not button then
		button = CreateFrame("Button", nil, scrollChild, "UIPanelButtonTemplate")
		button:SetText("Tour what's new in " .. name)
		local fs = button:GetFontString()
		button:SetSize(math.max(170, (fs and tonumber(fs:GetStringWidth()) or 150) + 30), 20)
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
	if not ns.WasFeatureTourSeen(seenKey) then
		ns.MarkFeatureTourSeen(seenKey)
		glowing[tour] = true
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

local function layout()
	used, headersUsed = 0, 0
	for _, button in pairs(tourButtons) do
		button:Hide()
	end
	local width = math.max(200, scroll:GetWidth())
	scrollChild:SetWidth(width)
	local y = -4

	local list = blocks()
	if not expandedInit and list[1] then
		for _, block in ipairs(list) do
			if block.own == 1 then
				expanded[block.key] = true
			end
		end
		expandedInit = true
	end
	for _, block in ipairs(list) do
		local entry, key = block.entry, block.key
		local header = getHeader()
		header:SetPoint("TOPLEFT", 0, y)
		header:SetPoint("RIGHT", scrollChild, "RIGHT", -4, 0)
		local tag = entry.shipped and "" or (entry.beta and ("  |cffffb84d(beta " .. entry.beta .. ")|r") or "  |cffff6060(unreleased)|r")
		header.text:SetText((expanded[key] and "[-] " or "[+] ") .. block.label .. "v" .. entry.version
			.. ((entry.date or "") ~= "" and (" - " .. entry.date) or "") .. tag)
		header:SetScript("OnClick", function()
			expanded[key] = not expanded[key]
			layout()
		end)
		y = y - 22

		if expanded[key] then
			if block.own <= FEATURE_TOUR_VERSIONS and ns.TOURS and ns.TOURS[block.tour] then
				local button = getTourButton(block.tour, block.label .. entry.version)
				button:SetPoint("TOPLEFT", 16, y - 2)
				y = y - 30
			end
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

-- released add-ons built on Worth Preparing, listed whether installed or not
local COMPANIONS = {
	{
		addon = "WorthPreparing_Loot",
		name = "Worth Preparing: Loot",
		text = "What every dungeon's bosses, rares, trash and quests give, a wishlist, and the next boss's loot inside.",
		url = "https://www.curseforge.com/wow/addons/worth-preparing-loot",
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

-- one line each: name, what it does, and whether you have it (or where to get it)
local function buildCompanions(parent, anchor, size)
	local list = companionList()
	if #list == 0 then
		return anchor
	end
	local label = sectionLabel(parent, "Add-ons for Worth Preparing", size)
	label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -14)
	local prev = label
	for i, c in ipairs(list) do
		local row = CreateFrame("Frame", nil, parent)
		row:SetHeight(16)
		row:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, i == 1 and -6 or -3)
		row:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
		local name = Skin.Text(row, "ARTWORK", "GameFontNormalSmall")
		name:SetPoint("LEFT", 0, 0)
		name:SetText(c.name)
		local installed, status = companionStatus(c.addon)
		local right
		if not installed and c.url then
			right = copyBox(row, c.url, 16)
			right:SetPoint("RIGHT", 0, 0)
			local text = Skin.Text(row, "ARTWORK", "GameFontDisableSmall")
			text:SetPoint("RIGHT", right, "LEFT", -6, 0)
			text:SetText(status .. ", get it at")
			right = text
		else
			right = Skin.Text(row, "ARTWORK", installed and "GameFontHighlightSmall" or "GameFontDisableSmall")
			right:SetPoint("RIGHT", 0, 0)
			right:SetText(status)
		end
		local desc = Skin.Text(row, "ARTWORK", "GameFontHighlightSmall")
		desc:SetPoint("LEFT", name, "RIGHT", 10, 0)
		desc:SetPoint("RIGHT", right, "LEFT", -14, 0)
		desc:SetJustifyH("LEFT")
		desc:SetWordWrap(false)
		desc:SetAlpha(0.75)
		desc:SetText(c.text or "")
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
		.. "Pick a dungeon to see if you're ready to go in, and if you're not, Guide Me takes you to everything you're missing.\n"
		.. "Please feel very free to share any feedback, bug reports, feature requests, etc with me, I'd love to hear from you.")

	local companions = buildCompanions(header, welcome, titleSize - 2)

	local patchNotesLabel = sectionLabel(header, "Patch Notes", titleSize - 2)
	patchNotesLabel:SetPoint("TOPLEFT", companions, "BOTTOMLEFT", 0, -14)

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
