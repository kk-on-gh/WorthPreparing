local ns = WorthPreparing
local Skin = ns.Skin

StaticPopupDialogs["WPREP_SKIN_RELOAD"] = {
	text = "Worth Preparing needs to reload your UI to change its look.",
	button1 = "Reload Now",
	button2 = "Later",
	OnAccept = function() ReloadUI() end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

StaticPopupDialogs["WPREP_CONFIRM_RESET_UI"] = {
	text = "Reset Worth Preparing's windows and the Mini Panel (position, size, scale, opacity) and minimap button? Your UI will reload.",
	button1 = "Reset UI",
	button2 = "Cancel",
	OnAccept = function()
		ns.ResetUISettings()
		ReloadUI()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

function ns.CreateOptionCheckbox(parent, x, y, text, checked, onClick, tooltip)
	local check = ns.CreateSmallCheckbox(parent, 24, checked, onClick)
	check:SetPoint("TOPLEFT", x, y)
	local label = Skin.Text(parent, "ARTWORK", "GameFontHighlightSmall")
	label:SetPoint("LEFT", check, "RIGHT", 4, 0)
	label:SetText(text)
	check.label = label
	if tooltip then
		ns.AttachHookTooltip(check, tooltip)
	end
	return check
end

local buildCheckbox = ns.CreateOptionCheckbox

local function buildSlider(parent, opts)
	local label = Skin.Text(parent, "ARTWORK", "GameFontNormalSmall")
	label:SetPoint("TOPLEFT", opts.x, opts.y)
	label:SetText(opts.label)

	local function formatValue(v)
		return tostring(math.floor(v * 100 + 0.5))
	end

	local slider = ns.CreateSmallSlider(parent, opts.width or 150, opts.min, opts.max, opts.step, opts.getValue, function() end)
	slider:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 2, -12)

	local lowText = Skin.Text(parent, "ARTWORK", "GameFontDisableSmall")
	lowText:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -2)
	lowText:SetText(formatValue(opts.min) .. "%")
	local highText = Skin.Text(parent, "ARTWORK", "GameFontDisableSmall")
	highText:SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT", 0, -2)
	highText:SetText(formatValue(opts.max) .. "%")

	local valueBox = ns.CreateSmallEditBox(parent, 36, 14)
	valueBox:SetPoint("TOP", slider, "BOTTOM", 0, -2)
	valueBox:SetText(formatValue(opts.getValue()))

	slider:SetScript("OnValueChanged", function(_, value)
		valueBox:SetText(formatValue(value))
		if not opts.commitOnRelease then
			opts.setValue(value)
		end
	end)
	if opts.commitOnRelease then
		slider:SetScript("OnMouseUp", function(self) opts.setValue(self:GetValue()) end)
	end

	local function applyBox()
		local num = tonumber(valueBox:GetText())
		if num then
			num = math.max(opts.min, math.min(opts.max, num / 100))
			slider:SetValue(num)
			opts.setValue(num)
		end
		valueBox:SetText(formatValue(opts.getValue()))
		valueBox:ClearFocus()
	end
	valueBox:SetScript("OnEnterPressed", applyBox)
	valueBox:SetScript("OnEditFocusLost", applyBox)
	valueBox:SetScript("OnEscapePressed", function(self)
		self:SetText(formatValue(opts.getValue()))
		self:ClearFocus()
	end)
end

function ns.CreateSectionBox(parent, y, height, title)
	local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	box:SetPoint("TOPLEFT", 12, y)
	box:SetPoint("TOPRIGHT", -12, y)
	box:SetHeight(height)
	ns.ApplyPanelBackdrop(box, 0.4)
	local titleText = Skin.Text(box, "ARTWORK", "GameFontNormal")
	titleText:SetPoint("TOPLEFT", 8, -6)
	titleText:SetText(title)
	Skin.Section(titleText)
	box.titleText = titleText
	-- by page and title: an add-on's page can reuse one of Worth Preparing's titles
	ns.tourBoxes[(ns.optionsPageBuilding or "wp") .. ":" .. title] = { box = box }
	return box
end

local createSectionBox = ns.CreateSectionBox

local function themeOptions()
	local options = {
		{ value = "default", text = "Default" },
		{ value = "dark", text = "Dark" },
	}
	if Skin.IsAvailable() then
		options[3] = { value = "ellesmere", text = "EllesmereUI" }
	elseif ns.GetSettings().theme == "ellesmere" then
		options[3] = { value = "ellesmere", text = "EllesmereUI (not loaded)" }
	end
	return options
end

local function themeTooltip()
	local text = "How Worth Preparing's window looks. Changes after a reload.\n\n"
		.. "Default: gold and parchment.\n"
		.. "Dark: flat and dark, with gold accents.\n"
		.. "EllesmereUI: your EllesmereUI look, font and accent color. Needs its Blizzard Skins+ module, "
		.. "with Worth Preparing left on under Window Skins > Third-Party Addons. Without them it uses Dark."
	if Skin.RequestedTheme() == "ellesmere" and Skin.Theme() == "dark" then
		text = text .. "\n\n|cffff6060Using Dark right now: EllesmereUI's skinning is off, or was turned on after Worth Preparing opened.|r"
	end
	return text
end

local function fontOptions()
	local saved = ns.GetSettings().font
	local options = { { value = "", text = "Theme default" } }
	local found = saved == ""
	for _, font in ipairs(Skin.ListFonts()) do
		options[#options + 1] = { value = font.name, text = font.name, font = font.path }
		found = found or font.name == saved
	end
	if not found then
		options[#options + 1] = { value = saved, text = saved .. " (missing)" }
	end
	return options
end

local function fontTooltip()
	local text = "The font for Worth Preparing's text. Changes after a reload.\n\n"
		.. "Lists the game's own fonts and any your other addons share (through LibSharedMedia).\n\n"
		.. "Theme default: the game's font, or your EllesmereUI font with that theme."
	if Skin.FontMissing() then
		text = text .. "\n\n|cffff6060Your font wasn't found, so the theme's own is in use. Was its addon turned off?|r"
	end
	return text
end

local function offerReload()
	local settings = ns.GetSettings()
	if settings.theme ~= Skin.RequestedTheme() or settings.font ~= Skin.RequestedFont() then
		StaticPopup_Show("WPREP_SKIN_RELOAD")
	else
		StaticPopup_Hide("WPREP_SKIN_RELOAD")
	end
end

local function buildWindowBox(parent, y)
	local height = 182
	local box = createSectionBox(parent, y, height, "General")
	local settings = ns.GetSettings()

	local themeLabel = ns.CreateLabel(box, "Theme", "GameFontHighlightSmall")
	themeLabel:SetPoint("TOPLEFT", 12, -34)
	local themeDropdown = ns.CreateDropdown(box, themeOptions, function(value) return settings.theme == value end, function(value)
		settings.theme = value
		offerReload()
	end, 150, 20)
	themeDropdown:SetPoint("LEFT", themeLabel, "RIGHT", 8, 0)
	ns.AttachHookTooltip(themeDropdown, themeTooltip)

	local fontLabel = ns.CreateLabel(box, "Font", "GameFontHighlightSmall")
	fontLabel:SetPoint("LEFT", themeDropdown, "RIGHT", 24, 0)
	local fontDropdown = ns.CreateDropdown(box, fontOptions, function(value) return settings.font == value end, function(value)
		settings.font = value
		offerReload()
	end, 180, 20, 320)
	fontDropdown:SetPoint("LEFT", fontLabel, "RIGHT", 8, 0)
	ns.AttachHookTooltip(fontDropdown, fontTooltip)

	buildSlider(box, {
		x = 10, y = -62, label = "Opacity", min = 0.3, max = 1.0, step = 0.05, width = 150,
		getValue = function() return settings.windowAlpha end,
		setValue = function(value)
			settings.windowAlpha = value
			ns.EnsureMainFrame():SetAlpha(value)
		end,
	})
	buildSlider(box, {
		x = 200, y = -62, label = "Scale", min = 0.6, max = 1.6, step = 0.05, width = 150, commitOnRelease = true,
		getValue = function() return settings.uiScale end,
		setValue = function(value)
			ns.EnsureMainFrame()
			ns.SetMainWindowScale(value)
		end,
	})

	-- two columns under the sliders, lined up with them
	buildCheckbox(box, 10, -124, "Show minimap icon", not settings.minimapIcon.hide, function(checked)
		ns.SetMinimapIconShown(checked)
	end)
	buildCheckbox(box, 200, -124, "List quests you've done", settings.showDone, function(checked)
		settings.showDone = checked
		ns.RefreshAll()
	end, "Shows a Done group under each dungeon's quests.")
	buildCheckbox(box, 10, -148, "Show dungeon art", settings.showArt, function(checked)
		settings.showArt = checked
		ns.RefreshAll()
	end, "The dungeon's banner behind its name: Blizzard's own art, from the game's Encounter Journal or the dungeon's loading screen.")
	buildCheckbox(box, 200, -148, "Show messages in chat", settings.chatMessages ~= false, function(checked)
		settings.chatMessages = checked
	end, "Every line Worth Preparing (and add-ons built on it, like Worth Preparing: Loot) puts in your chat window: "
		.. "reminders, notes and replies to /wprep.\n\nOff, they all stay quiet.")
	return y - height - 6
end

local HEART_TEXTURE = "Interface\\AddOns\\WorthPreparing\\Media\\Heart.png"
local creditPopup

local function showCreditPopup(credits)
	if not creditPopup then
		local popup = ns.CreatePopupFrame("WPrepCreditPopup", 340, 140, "Community Credit")
		popup.body = Skin.Text(popup, "ARTWORK", "GameFontHighlightSmall")
		popup.body:SetPoint("TOPLEFT", 20, -46)
		popup.body:SetPoint("RIGHT", -20, 0)
		popup.body:SetJustifyH("LEFT")
		popup.body:SetWordWrap(true)
		popup.footer = Skin.Text(popup, "ARTWORK", "GameFontDisableSmall")
		popup.footer:SetPoint("TOPLEFT", popup.body, "BOTTOMLEFT", 0, -14)
		popup.footer:SetText("Thanks for helping make Worth Preparing better!")
		creditPopup = popup
	end
	local lines = {}
	for _, credit in ipairs(credits) do
		lines[#lines + 1] = ns.CreditTextTwoLine(credit)
	end
	creditPopup.body:SetText(table.concat(lines, "\n\n"))
	creditPopup:SetHeight(46 + creditPopup.body:GetStringHeight() + 14 + creditPopup.footer:GetStringHeight() + 26)
	creditPopup:Show()
end

-- one heart per section, top right: hover for the credit, click for the popup
local function attachCreditHeart(box, page)
	local credits = ns.GetCreditsForPage(page)
	if #credits == 0 then
		return
	end
	local heart = CreateFrame("Button", nil, box)
	heart:SetSize(14, 14)
	heart:SetPoint("TOPRIGHT", -10, -8)
	heart:SetFrameLevel(box:GetFrameLevel() + 20)
	heart:SetNormalTexture(HEART_TEXTURE)
	heart:SetHighlightTexture(HEART_TEXTURE, "ADD")
	ns.RegisterTourTarget("options.heart." .. page, heart)
	ns.AttachHookTooltip(heart, function()
		local lines = {}
		for _, credit in ipairs(credits) do
			lines[#lines + 1] = ns.CreditTextTwoLine(credit)
		end
		return table.concat(lines, "\n\n")
	end)
	heart:SetScript("OnClick", function() showCreditPopup(credits) end)
end

local function buildListBox(parent, y)
	local height = 96
	local box = createSectionBox(parent, y, height, "Dungeon list")
	local settings = ns.GetSettings()
	attachCreditHeart(box, "list")

	buildCheckbox(box, 10, -30, "Hide finished dungeons", settings.hideFinished, function(checked)
		settings.hideFinished = checked
		ns.RefreshAll()
	end, "Moves dungeons you've done every quest for to \"Hidden dungeons\" in the Dungeons tab's dropdown. "
		.. "Showing one again from there keeps it in the list.\n\n\"Finished dungeons\" still lists them all.")
	buildCheckbox(box, 200, -30, "Hide dungeons with no quests", settings.hideNoQuests, function(checked)
		settings.hideNoQuests = checked
		ns.RefreshAll()
	end, "Moves dungeons with no quests for this character to \"Hidden dungeons\" in the Dungeons tab's dropdown. "
		.. "Showing one again from there keeps it in the list.")

	local hiddenText = ns.CreateLabel(box, "", "GameFontHighlightSmall")
	hiddenText:SetPoint("TOPLEFT", 14, -68)
	local unhide = ns.CreateButton(box, "Show them all again", 150, 22, function()
		ns.UnhideAllDungeons()
	end, "Puts every dungeon this character hid back in the lists, whatever the two options above say.")
	unhide:SetPoint("LEFT", hiddenText, "RIGHT", 10, 0)
	local function refresh()
		local count = ns.HiddenDungeonCount()
		hiddenText:SetText(count == 0 and "This character hasn't hidden any dungeons. Right-click one in the Dungeons tab's list to hide it."
			or (count == 1 and "This character hid 1 dungeon." or ("This character hid " .. count .. " dungeons.")))
		unhide:SetShown(count > 0)
	end
	ns.AttachHookTooltip(hiddenText, function()
		local names = {}
		for name in pairs(ns.HiddenDungeons()) do
			names[#names + 1] = name
		end
		table.sort(names)
		local where = "Each character hides its own. Hidden dungeons stay out of every list. \"Hidden dungeons\" in the Dungeons tab's dropdown shows them, and searching still finds them."
		return #names > 0 and ("You hid: " .. table.concat(names, ", ") .. "\n\n" .. where) or where
	end)
	hiddenText:EnableMouse(true)
	box:HookScript("OnShow", refresh)
	unhide:HookScript("OnClick", refresh)
	refresh()
	return y - height - 6
end

local function waypointOptions()
	local options = {}
	for _, option in ipairs(ns.Waypoints.BACKENDS) do
		local text = option.text
		if not ns.Waypoints.Available(option.value) then
			text = text .. " (not loaded)"
		end
		options[#options + 1] = { value = option.value, text = text }
	end
	return options
end

local function buildGuideBox(parent, y)
	local height = 178
	local box = createSectionBox(parent, y, height, "Guide")
	local settings = ns.GetSettings()

	local label = ns.CreateLabel(box, "Waypoints through", "GameFontHighlightSmall")
	label:SetPoint("TOPLEFT", 12, -34)
	local dropdown = ns.CreateDropdown(box, waypointOptions, function(value) return settings.waypoints == value end, function(value)
		settings.waypoints = value
		ns.Waypoints.Clear()
		ns.UpdateGuideSoon()
	end, 190, 20)
	dropdown:SetPoint("LEFT", label, "RIGHT", 8, 0)
	ns.AttachHookTooltip(dropdown, "Where Guide Me and Go send each stop.\n\n"
		.. "Automatic: Shortest Path Forever (routes with flights, boats and portals), else TomTom's arrow, "
		.. "else the game's own map pin (which WaypointUI and similar addons follow).\n\n"
		.. "A pick that isn't loaded falls back to the game's pin.")

	buildCheckbox(box, 10, -60, "Remind me if I enter a dungeon missing quests", settings.announceOnEnter, function(checked)
		settings.announceOnEnter = checked
	end, "A note in your own chat window when you walk into a dungeon you still have quests to get for. "
		.. "It's never sent to your group or anyone else.")
	buildCheckbox(box, 10, -84, "Show the Mini Panel while Guide Me runs", settings.guideWindow, function(checked)
		settings.guideWindow = checked
		ns.RefreshAll()
	end, "The Mini Panel is a small window with the next stop, where it is and how far, that stays up while you're being guided. "
		.. "Drag it anywhere. Closing it hides it for that trip; /wprep guide brings it back.")

	-- add-ons that borrow the window follow these too
	buildSlider(box, {
		x = 10, y = -112, label = "Mini Panel opacity", min = 0.3, max = 1.0, step = 0.05, width = 150,
		getValue = function() return settings.guideAlpha end,
		setValue = function(value) ns.SetGuideWindowAlpha(value) end,
	})
	buildSlider(box, {
		x = 200, y = -112, label = "Mini Panel scale", min = 0.6, max = 2.0, step = 0.05, width = 150, commitOnRelease = true,
		getValue = function() return settings.guideScale end,
		setValue = function(value) ns.SetGuideWindowScale(value) end,
	})
	return y - height - 6
end

local function buildCharactersBox(parent, y)
	local height = 120
	local box = createSectionBox(parent, y, height, "Characters")
	local settings = ns.GetSettings()
	buildCheckbox(box, 10, -30, "Show full character names", settings.fullNames, function(checked)
		settings.fullNames = checked
		ns.RefreshAll()
	end, "First name and surname everywhere (Roster, the Character picker, \"Also ready\").\n\n"
		.. "Off, it's just the first name, except for characters that share one, which always show their surname.")
	buildCheckbox(box, 10, -54, "Count class quests", settings.countClassQuests, function(checked)
		settings.countClassQuests = checked
		ns.Readiness.Invalidate()
		ns.RefreshAll()
	end, "Class quests (the paladin weapon chains, warrior armor and so on) count for the class they belong to: "
		.. "they show in that character's list and its verdicts, tagged with the class.\n\n"
		.. "Off, they're left out everywhere, for every character.")

	local shownLabel = ns.CreateLabel(box, "Characters to show", "GameFontHighlightSmall")
	shownLabel:SetPoint("TOPLEFT", 12, -88)
	local shown = ns.CreateMultiDropdown(box, ns.FillCharactersMenu, ns.CharactersShownText, 190, 20)
	shown:SetPoint("LEFT", shownLabel, "RIGHT", 8, 0)
	ns.AttachHookTooltip(shown, "Which of your characters show on the Roster, in the Viewing picker and in \"Also ready\". "
		.. "The one you're playing always shows.\n\nRight-click a name on the Roster to hide or forget it there too.")
	box:HookScript("OnShow", shown.Refresh)
	return y - height - 6
end

local function buildDangerBox(parent, y)
	local height = 64
	local box = createSectionBox(parent, y, height, "Danger Zone")
	box.titleText:SetTextColor(1, 0.4, 0.4)
	local resetUI = ns.CreateButton(box, "Reset UI", 100, 22, function() StaticPopup_Show("WPREP_CONFIRM_RESET_UI") end,
		"Position, size, scale and opacity of the main window and the Mini Panel, and the minimap button. Reloads your UI.")
	resetUI:SetPoint("TOPLEFT", 10, -30)
	return y - height - 6
end

-- a scrolling page; its child is what the sections go on
local function createPage(parent, top)
	local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
	ns.SetGentleScroll(scroll)
	Skin.ScrollBar(scroll)
	scroll:SetPoint("TOPLEFT", 0, top)
	scroll:SetPoint("BOTTOMRIGHT", -34, 0)
	local child = CreateFrame("Frame", nil, scroll)
	scroll:SetScrollChild(child)
	scroll:SetScript("OnSizeChanged", function(_, width) child:SetWidth(width) end)
	child:SetWidth(math.max(600, parent:GetWidth() - 34))
	return scroll, child
end

local function buildCorePage(child)
	local y = -2
	y = buildWindowBox(child, y)
	y = buildListBox(child, y)
	y = buildGuideBox(child, y)
	-- only with an add-on that has pieces for it; its height follows the selected piece's settings, so
	-- what's under it hangs from it
	local rest, top, mini = child, y, nil
	local function fit()
		if mini then
			child:SetHeight(-top + mini:GetHeight() + 6 + rest:GetHeight())
		end
	end
	mini = ns.MiniPanel.BuildOptionsBox(child, y, fit)
	if mini then
		rest = CreateFrame("Frame", nil, child)
		rest:SetPoint("TOPLEFT", mini, "BOTTOMLEFT", -12, -6)
		rest:SetPoint("TOPRIGHT", mini, "BOTTOMRIGHT", 12, -6)
		y = 0
	end
	y = buildCharactersBox(rest, y)
	y = buildDangerBox(rest, y)

	local about = ns.CreateLabel(rest, "Worth Preparing " .. ns.GetAddonVersion()
		.. ". Quest data comes live from ForeverDungeonJournal, so it's as current as your copy of that addon.", "GameFontDisableSmall")
	about:SetPoint("TOPLEFT", 14, y - 6)
	about:SetPoint("RIGHT", -14, 0)
	if mini then
		rest:SetHeight(-y + 40)
		fit()
	else
		child:SetHeight(-y + 40)
	end
end

-- add-ons' pages (UI/API.lua) get a row of buttons above; without any, Options is the one page it always was
function ns.BuildOptionsPanel(parent)
	local plugins = ns.pluginOptions or {}
	if #plugins == 0 then
		local scroll, child = createPage(parent, -4)
		buildCorePage(child)
		ns.SelectOptionsSubTab = function() end
		return
	end
	local pages, buttons, indexOf = {}, {}, {}
	local function show(index)
		for i, page in ipairs(pages) do
			page:SetShown(i == index)
			Skin.SetTabSelected(buttons[i], i == index)
			if not Skin.IsActive() then
				if i == index then
					buttons[i]:LockHighlight()
				else
					buttons[i]:UnlockHighlight()
				end
			end
		end
	end
	local specs = { { id = "wp", label = "Worth Preparing" } }
	for _, spec in ipairs(plugins) do
		specs[#specs + 1] = spec
	end
	local prev
	for i, spec in ipairs(specs) do
		local button = ns.CreateButton(parent, spec.label, 120, 22, function() show(i) end, nil, "ButtonTab")
		local fs = button:GetFontString()
		button:SetWidth(math.max(90, (fs and tonumber(fs:GetStringWidth()) or 80) + 28))
		if prev then
			button:SetPoint("LEFT", prev, "RIGHT", 1, 0)
		else
			button:SetPoint("TOPLEFT", 12, -2)
		end
		prev = button
		buttons[i] = button
		indexOf[spec.id] = i
		local scroll, child = createPage(parent, -30)
		pages[i] = scroll
		ns.optionsPageBuilding = spec.id
		if i == 1 then
			buildCorePage(child)
		else
			local ok, height = xpcall(function() return spec.build(child) end, geterrorhandler and geterrorhandler() or print)
			if ok then
				child:SetHeight(tonumber(height) or 400)
			else
				local note = ns.CreateLabel(child, (spec.addon or spec.label) .. " hit an error building its options. /reload to try again.", "GameFontHighlight")
				note:SetPoint("TOPLEFT", 20, -20)
			end
		end
	end
	ns.optionsPageBuilding = nil
	show(1)
	-- the tour: "wp" is Worth Preparing's own page, else an add-on's id
	ns.SelectOptionsSubTab = function(id)
		show(indexOf[id or "wp"] or 1)
	end
end
