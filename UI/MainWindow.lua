local ns = WorthPreparing
local Skin = ns.Skin

local MIN_WIDTH, MIN_HEIGHT = 760, 460
local DEFAULT_WIDTH, DEFAULT_HEIGHT = 900, 560
local MINIMIZED_WIDTH, MINIMIZED_HEIGHT = 280, 56
local CONTENT_TOP = 68
local SKINNED_TAB_HEIGHT, SKINNED_CONTENT_TOP, SKINNED_MINIMIZED_HEIGHT = 26, 62, 30
local LIST_MIN_WIDTH, DETAIL_MIN_WIDTH = 240, 420

local TAB_DUNGEONS = 1

local mainFrame
local contents = {}
local tabButtons = {}
-- in bar order, set when the window is built: core tabs, add-on tabs (UI/API.lua), then Options and About
local tabs, tabIndex = {}, {}

-- the world map and its quest log sit a layer below this window: step back while the map is up, so
-- whatever opened it (a quest click, a Map button, M) shows in front; a click on the window brings it back
local mapHooked, clickWatch

-- which of the two the frame under the mouse belongs to: this window, the map, or neither
local function clickedOn()
	local map = _G.WorldMapFrame
	local foci = GetMouseFoci and GetMouseFoci() or { GetMouseFocus and GetMouseFocus() }
	for _, frame in ipairs(foci or {}) do
		local f, depth = frame, 0
		while f and depth < 30 do
			if f == mainFrame then
				return "window"
			elseif f == map then
				return "map"
			end
			f, depth = f.GetParent and f:GetParent(), depth + 1
		end
	end
end

local function frontLayer(front)
	if mainFrame and not (InCombatLockdown() and mainFrame:IsProtected()) then
		mainFrame:SetFrameStrata(front and "HIGH" or "LOW")
	end
end

-- while the map is up, whichever of the two you click comes to the front
local function watchClicks(on)
	if not clickWatch then
		clickWatch = CreateFrame("Frame")
		clickWatch:SetScript("OnEvent", function()
			if not mainFrame:IsShown() then
				return
			end
			local hit = clickedOn()
			if hit then
				frontLayer(hit == "window")
			end
		end)
	end
	if on then
		pcall(clickWatch.RegisterEvent, clickWatch, "GLOBAL_MOUSE_DOWN")
	else
		clickWatch:UnregisterEvent("GLOBAL_MOUSE_DOWN")
	end
end

function ns.KeepBehindMap()
	local map = _G.WorldMapFrame
	if mapHooked or not (map and mainFrame) then
		return
	end
	mapHooked = true
	map:HookScript("OnShow", function() frontLayer(false) watchClicks(true) end)
	map:HookScript("OnHide", function() frontLayer(true) watchClicks(false) end)
	if map:IsShown() then
		frontLayer(false)
		watchClicks(true)
	end
end

local function screenSize()
	local scale = mainFrame and mainFrame:GetScale() or ns.GetSettings().uiScale or 1
	return UIParent:GetWidth() / scale, UIParent:GetHeight() / scale
end

local function savePosition()
	local settings = ns.GetSettings()
	local point, _, relativePoint, x, y = mainFrame:GetPoint()
	settings.windowPoint, settings.windowRelativePoint, settings.windowX, settings.windowY = point, relativePoint, x, y
end

local function saveSize()
	local settings = ns.GetSettings()
	settings.windowWidth, settings.windowHeight = mainFrame:GetSize()
end

-- hand-rolled: StartSizing misbehaves under a custom SetScale
local function createResizeGrip()
	local grip = CreateFrame("Button", nil, mainFrame)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -4, 4)
	grip:SetNormalTexture("Interface/ChatFrame/UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface/ChatFrame/UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface/ChatFrame/UI-ChatIM-SizeGrabber-Down")
	Skin.ResizeGrip(grip)
	local startX, startY, startW, startH
	local function onResize()
		local scale = mainFrame:GetEffectiveScale()
		local x, y = GetCursorPosition()
		x, y = x / scale, y / scale
		local screenWidth, screenHeight = screenSize()
		local w = math.max(MIN_WIDTH, math.min(screenWidth, startW + (x - startX)))
		local h = math.max(MIN_HEIGHT, math.min(screenHeight, startH - (y - startY)))
		mainFrame:SetSize(w, h)
	end
	grip:SetScript("OnMouseDown", function(self)
		local left, top = mainFrame:GetLeft(), mainFrame:GetTop()
		mainFrame:ClearAllPoints()
		mainFrame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
		local scale = mainFrame:GetEffectiveScale()
		local x, y = GetCursorPosition()
		startX, startY = x / scale, y / scale
		startW, startH = mainFrame:GetSize()
		self:SetScript("OnUpdate", onResize)
	end)
	grip:SetScript("OnMouseUp", function(self)
		self:SetScript("OnUpdate", nil)
		savePosition()
		saveSize()
	end)
	return grip
end

function ns.RefreshFooter()
	if not mainFrame then
		return
	end
	local parts = { "Level " .. ns.PlayerLevel() }
	if ns.Journal.Available() then
		local ready, missing = 0, 0
		for _, dungeon in ipairs(ns.Journal.Dungeons()) do
			if ns.Readiness.NearLevel(dungeon) then
				local verdict = ns.Readiness.Evaluate(dungeon).verdict
				if verdict == "ready" then
					ready = ready + 1
				elseif verdict == "missing" then
					missing = missing + 1
				end
			end
		end
		parts[#parts + 1] = "At your level: " .. ready .. " ready, " .. missing .. " missing quests"
		mainFrame.footerData.text:SetText("\124\124  Data: Dungeon Journal " .. (ns.Journal.Version() or ""))
		mainFrame.footerData:SetShown(not mainFrame.isMinimized)
	else
		parts[#parts + 1] = ns.ColorText("ForeverDungeonJournal isn't loaded", ns.COLORS.bad)
		mainFrame.footerData:Hide()
	end
	mainFrame.footer:SetText(table.concat(parts, "  \124\124  "))
	mainFrame.footerData:SetSize(mainFrame.footerData.text:GetStringWidth() + 4, 16)
end

local function layoutSplit()
	local content = contents[TAB_DUNGEONS]
	if not content or not content.listPane then
		return
	end
	local total = content:GetWidth() - 24
	if total <= 0 then
		return
	end
	local listWidth = math.floor(total * (ns.GetSettings().listSplit or 0.36))
	listWidth = math.max(LIST_MIN_WIDTH, math.min(listWidth, total - DETAIL_MIN_WIDTH))
	content.listPane:SetWidth(listWidth)
end

local function createDungeonsContent(content)
	local listPane = CreateFrame("Frame", nil, content)
	listPane:SetPoint("TOPLEFT", 12, -4)
	listPane:SetPoint("BOTTOMLEFT", 12, 0)
	listPane:SetWidth(300)
	content.listPane = listPane

	local divider = CreateFrame("Button", nil, content)
	divider:SetWidth(8)
	divider:SetPoint("TOPLEFT", listPane, "TOPRIGHT", 0, 0)
	divider:SetPoint("BOTTOMLEFT", listPane, "BOTTOMRIGHT", 0, 0)
	local line = divider:CreateTexture(nil, "ARTWORK")
	line:SetPoint("TOP", 0, -4)
	line:SetPoint("BOTTOM", 0, 4)
	line:SetWidth(1)
	Skin.Line(line, 0.3)
	local lineHover = divider:CreateTexture(nil, "HIGHLIGHT")
	lineHover:SetAllPoints()
	Skin.Accent(lineHover, 0.25)
	divider:SetScript("OnMouseDown", function(self)
		self:SetScript("OnUpdate", function()
			local x = GetCursorPosition() / content:GetEffectiveScale()
			local total = content:GetWidth() - 24
			ns.GetSettings().listSplit = math.max(0.2, math.min(0.6, (x - content:GetLeft() - 12) / total))
			layoutSplit()
		end)
	end)
	divider:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
	ns.AttachHookTooltip(divider, "Drag to resize the list.")

	local detailPane = CreateFrame("Frame", nil, content)
	detailPane:SetPoint("TOPLEFT", divider, "TOPRIGHT", 0, 0)
	detailPane:SetPoint("BOTTOMRIGHT", -12, 0)

	ns.BuildDungeonList(listPane)
	ns.BuildDungeonDetail(detailPane)
	content:SetScript("OnSizeChanged", layoutSplit)
end

local function tabList()
	local list = {
		{ id = "dungeons", label = "Dungeons & Raids", build = createDungeonsContent, perCharacter = true },
		{ id = "roster", label = "Roster", build = function(c) ns.BuildRosterPanel(c) end },
		{ id = "party", label = "Party", build = function(c) ns.BuildPartyPanel(c) end },
	}
	for _, spec in ipairs(ns.pluginTabs or {}) do
		list[#list + 1] = spec
	end
	list[#list + 1] = { id = "options", label = "Options", build = function(c) ns.BuildOptionsPanel(c) end }
	list[#list + 1] = { id = "about", label = "About", build = function(c) ns.BuildAboutPanel(c) end }
	return list
end

-- an add-on's error shows in the usual error frame and leaves the rest of the window working
local function guarded(tab, fn, ...)
	if not tab.plugin then
		return fn(...)
	end
	if tab.broken then
		return
	end
	local args = { ... }
	local ok = xpcall(function() fn(unpack(args)) end, geterrorhandler and geterrorhandler() or print)
	if not ok then
		tab.broken = true
	end
end

local function buildTab(tab, content)
	guarded(tab, tab.build, content)
	if tab.broken then
		local note = ns.CreateLabel(content, (tab.addon or tab.label) .. " hit an error building this tab. /reload to try again, and please report it to that add-on.", "GameFontHighlight")
		note:SetPoint("TOPLEFT", 20, -20)
		note:SetPoint("RIGHT", -20, 0)
		note:SetWordWrap(true)
	end
end

local function refreshPluginTabs()
	for i, tab in ipairs(tabs) do
		if tab.plugin and tab.refresh and contents[i] and contents[i]:IsShown() then
			guarded(tab, tab.refresh)
		end
	end
end

-- "Viewing": whose character every per-character tab answers for, on the tab bar's right
local VIEW_RIGHT, VIEW_MAX, VIEW_MIN = 14, 170, 70
local viewBar, compactView

local function viewingOptions()
	local options = {}
	for _, snapshot in ipairs(ns.Characters.List()) do
		local r, g, b = ns.Characters.ClassColor(snapshot)
		local text = ns.ColorText(ns.Characters.Name(snapshot), { r, g, b })
		if not compactView then
			text = text .. " (" .. tostring(snapshot.level or "?") .. ")"
		end
		options[#options + 1] = { value = snapshot.key, text = text }
	end
	if #options == 0 then
		options[1] = { value = "", text = UnitName("player") or "You" }
	end
	return options
end

local function createViewBar()
	local skinned = Skin.IsActive()
	viewBar = CreateFrame("Frame", nil, mainFrame)
	viewBar:SetPoint("TOPRIGHT", -VIEW_RIGHT, skinned and -32 or -36)
	viewBar:SetHeight(skinned and SKINNED_TAB_HEIGHT or 32)
	viewBar:SetWidth(200)

	viewBar.dropdown = ns.CreateDropdown(viewBar, viewingOptions, function(value)
		return value == (ns.viewingKey or ns.Characters.CurrentKey() or "")
	end, function(value)
		ns.openedElsewhere = false
		ns.SetViewing(value ~= "" and value or nil)
	end, VIEW_MAX, 22)
	viewBar.dropdown:SetPoint("RIGHT", -4, 0)
	ns.AttachHookTooltip(viewBar.dropdown, "Which character to show. Every tab that's about one character follows it, add-on tabs too, "
		.. "and it goes back to the character you're playing each time the window opens.\n\n"
		.. "Other characters are as of their last logout; the Roster tab shows them all side by side.")

	viewBar.back = ns.CreateButton(viewBar, "x", 20, 20, function() ns.SetViewing(nil) end)
	ns.SetSign(viewBar.back, "x")
	viewBar.back:SetPoint("RIGHT", viewBar.dropdown, "LEFT", -2, 0)
	ns.AttachHookTooltip(viewBar.back, function()
		local current = ns.Characters.Get(ns.Characters.CurrentKey() or "")
		return "Back to " .. (current and ns.Characters.Name(current) or "the character you're playing") .. "."
	end)

	viewBar.label = Skin.Text(viewBar, "ARTWORK", "GameFontNormalSmall")
	viewBar.label:SetText("Viewing")
	local pulse = viewBar.label:CreateAnimationGroup()
	pulse:SetLooping("BOUNCE")
	local fade = pulse:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0.25)
	fade:SetDuration(1)
	fade:SetSmoothing("IN_OUT")
	viewBar.label.pulse = pulse
	ns.RegisterTourTarget("viewing", viewBar)
end

local function layoutViewBar()
	if not viewBar then
		return
	end
	local spec = tabs[mainFrame.selectedTab or 1]
	local shown = spec and spec.perCharacter and not mainFrame.isMinimized or false
	viewBar:SetShown(shown)
	if not shown then
		return
	end
	local viewing = ns.ViewingCharacter()
	local room = VIEW_MAX + 80
	local right, last = mainFrame:GetRight(), tabButtons[#tabButtons]
	local tabRight = last and last:GetRight()
	if right and tabRight then
		room = right - VIEW_RIGHT - tabRight - 10
	end
	viewBar.back:SetShown(viewing ~= nil)
	room = room - 8 - (viewing and 22 or 0)
	local labelWidth = viewBar.label:GetStringWidth() + 6
	-- someone else's view keeps the label, the dropdown gives up room first
	local showLabel = room - labelWidth >= (viewing and VIEW_MIN or 100)
	if showLabel then
		room = room - labelWidth
	end
	compactView = room < 140
	local width = math.max(VIEW_MIN, math.min(VIEW_MAX, room))
	viewBar.dropdown:SetWidth(width)
	viewBar.dropdown:Refresh()
	viewBar.label:SetShown(showLabel)
	viewBar.label:ClearAllPoints()
	viewBar.label:SetPoint("RIGHT", viewing and viewBar.back or viewBar.dropdown, "LEFT", -6, 0)
	viewBar:SetWidth(width + 8 + (viewing and 22 or 0) + (showLabel and labelWidth or 0))
	local pulse = viewBar.label.pulse
	-- both pulses start together so they stay in step
	if viewing and not pulse:IsPlaying() and viewBar.dropdown.pulse then
		viewBar.dropdown.pulse:Stop()
	end
	ns.SetPulsing(viewBar.dropdown, viewing ~= nil)
	if viewing then
		viewBar.label:SetTextColor(unpack(ns.COLORS.bad))
		if not pulse:IsPlaying() then
			pulse:Play()
		end
	else
		pulse:Stop()
		viewBar.label:SetAlpha(1)
		viewBar.label:SetTextColor(0.6, 0.6, 0.6)
	end
end

local function selectTab(index)
	for i, content in ipairs(contents) do
		content:SetShown(i == index)
	end
	if index == TAB_DUNGEONS then
		layoutSplit()
	end
	layoutViewBar()
	ns.RefreshAll()
end

local function setTab(index)
	if PanelTemplates_SetTab then
		PanelTemplates_SetTab(mainFrame, index)
	end
	mainFrame.selectedTab = index
	for i, tab in ipairs(tabButtons) do
		Skin.SetTabSelected(tab, i == index)
	end
	selectTab(index)
end

local function createTabs()
	local prevTab
	local skinned = Skin.IsActive()
	for i, spec in ipairs(tabs) do
		local label = spec.label
		local tab = CreateFrame("Button", "WPrepFrameTab" .. i, mainFrame, "PanelTabButtonTemplate")
		tab:SetText(label)
		tab:SetID(i)
		if prevTab then
			tab:SetPoint("LEFT", prevTab, "RIGHT", skinned and 1 or -8, 0)
		else
			tab:SetPoint("TOPLEFT", skinned and 12 or 14, skinned and -32 or -36)
		end
		tab:SetScript("OnClick", function(self) setTab(self:GetID()) end)
		if Skin.Tab(tab) then
			tab:SetHeight(SKINNED_TAB_HEIGHT)
		end
		prevTab = tab
		tabButtons[i] = tab
		ns.RegisterTourTarget("tab." .. spec.id, tab)
	end
	if PanelTemplates_SetNumTabs then
		PanelTemplates_SetNumTabs(mainFrame, #tabs)
		PanelTemplates_SetTab(mainFrame, 1)
	end
	mainFrame.selectedTab = 1
	for i, tab in ipairs(tabButtons) do
		Skin.SetTabSelected(tab, i == 1)
	end
end

local function createMainFrame()
	mainFrame = CreateFrame("Frame", "WPrepFrame", UIParent, "BackdropTemplate")
	tinsert(UISpecialFrames, "WPrepFrame")

	local settings = ns.GetSettings()
	mainFrame:SetScale(settings.uiScale)
	local screenWidth, screenHeight = screenSize()
	local width = math.max(settings.windowWidth or DEFAULT_WIDTH, MIN_WIDTH)
	local height = math.max(settings.windowHeight or DEFAULT_HEIGHT, MIN_HEIGHT)
	mainFrame:SetSize(math.min(width, screenWidth), math.min(height, screenHeight))
	if settings.windowPoint then
		mainFrame:SetPoint(settings.windowPoint, UIParent, settings.windowRelativePoint or settings.windowPoint, settings.windowX, settings.windowY)
	else
		mainFrame:SetPoint("CENTER")
	end
	mainFrame:SetFrameStrata("HIGH")
	mainFrame:SetToplevel(true)
	ns.KeepBehindMap()
	mainFrame:SetResizable(true)
	mainFrame:SetClampedToScreen(true)
	if mainFrame.SetResizeBounds then
		mainFrame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, screenWidth, screenHeight)
	end
	if mainFrame.SetDontSavePosition then
		mainFrame:SetDontSavePosition(true)
	end
	ns.MakeMovable(mainFrame, savePosition)
	local skinned = Skin.Window(mainFrame)
	if not skinned then
		mainFrame:SetBackdrop({
			edgeFile = "Interface/DialogFrame/UI-DialogBox-Border",
			edgeSize = 32,
			insets = { left = 11, right = 12, top = 12, bottom = 11 },
		})
		mainFrame:SetBackdropBorderColor(0.85, 0.68, 0.3, 1)
	end
	mainFrame:SetAlpha(settings.windowAlpha)
	mainFrame:Hide()

	local footerBand
	if skinned then
		footerBand = Skin.CreateArtHost(mainFrame):CreateTexture(nil, "BACKGROUND", nil, -4)
		footerBand:SetPoint("BOTTOMLEFT", 0, 0)
		footerBand:SetPoint("BOTTOMRIGHT", 0, 0)
		footerBand:SetHeight(34)
		Skin.Band(footerBand)
	else
		local fill = mainFrame:CreateTexture(nil, "BACKGROUND", nil, -8)
		fill:SetPoint("TOPLEFT", 11, -9)
		fill:SetPoint("BOTTOMRIGHT", -9, 8)
		fill:SetColorTexture(0.1, 0.08, 0.06, 1)

		local headerBand = mainFrame:CreateTexture(nil, "BACKGROUND", nil, -4)
		headerBand:SetPoint("TOPLEFT", 14, -12)
		headerBand:SetPoint("TOPRIGHT", -14, -12)
		headerBand:SetHeight(22)
		headerBand:SetColorTexture(0.42, 0.3, 0.14, 1)

		footerBand = mainFrame:CreateTexture(nil, "BACKGROUND", nil, -4)
		footerBand:SetPoint("BOTTOMLEFT", 14, 12)
		footerBand:SetPoint("BOTTOMRIGHT", -14, 12)
		footerBand:SetHeight(22)
		footerBand:SetColorTexture(0.42, 0.3, 0.14, 1)

		for _, band in ipairs({ headerBand, footerBand }) do
			local grain = mainFrame:CreateTexture(nil, "BACKGROUND", nil, -3)
			grain:SetAllPoints(band)
			grain:SetTexture("Interface\\AchievementFrame\\UI-Achievement-Parchment-Horizontal")
			grain:SetVertexColor(0.75, 0.6, 0.35, 0.75)
			band.grain = grain
		end
	end

	local title = Skin.Text(mainFrame, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOP", 0, -14)
	title:SetText("Worth Preparing")
	Skin.Title(title, mainFrame)

	local close = ns.CreateButton(mainFrame, "X", 20, 20, function() mainFrame:Hide() end, nil, "CloseButton")
	close:SetPoint("TOPRIGHT", -18, -13)
	Skin.CloseButton(close, mainFrame)

	local minimizeButton = ns.CreateButton(mainFrame, "_", 20, skinned and 18 or 20)
	minimizeButton:SetPoint("RIGHT", close, "LEFT", -4, 0)
	ns.SetSign(minimizeButton, "_")

	mainFrame.footer = Skin.Text(mainFrame, "ARTWORK", "GameFontNormalSmall")
	mainFrame.footer:SetPoint("LEFT", footerBand, "LEFT", skinned and 14 or 6, 0)
	if skinned then
		Skin.SetFont(mainFrame.footer, "GameFontHighlight")
		mainFrame.footer:SetTextColor(1, 1, 1, 0.7)
	else
		local footerFont, _, footerFlags = mainFrame.footer:GetFont()
		mainFrame.footer:SetFont(footerFont, 12, footerFlags)
		mainFrame.footer:SetTextColor(0.06, 0.04, 0.02, 1)
		mainFrame.footer:SetShadowOffset(0, 0)
	end

	-- its own frame so the credit shows on hovering just this part
	local footerData = CreateFrame("Frame", nil, mainFrame)
	footerData:SetPoint("LEFT", mainFrame.footer, "RIGHT", 8, 0)
	footerData:SetSize(10, 16)
	footerData.text = Skin.Text(footerData, "ARTWORK", "GameFontNormalSmall")
	footerData.text:SetPoint("LEFT")
	footerData.text:SetFont(mainFrame.footer:GetFont())
	footerData.text:SetTextColor(mainFrame.footer:GetTextColor())
	footerData.text:SetShadowOffset(mainFrame.footer:GetShadowOffset())
	ns.AttachTooltip(footerData, "Thanks to Exehn for the wonderful DungeonJournal quest data!")
	mainFrame.footerData = footerData

	tabs = tabList()
	for i, spec in ipairs(tabs) do
		tabIndex[spec.id] = i
	end
	createTabs()
	createViewBar()
	mainFrame:HookScript("OnSizeChanged", layoutViewBar)

	for i = 1, #tabs do
		local content = CreateFrame("Frame", nil, mainFrame)
		content:SetPoint("TOPLEFT", 0, skinned and -SKINNED_CONTENT_TOP or -CONTENT_TOP)
		content:SetPoint("BOTTOMRIGHT", 0, 44)
		content:Hide()
		contents[i] = content
	end
	for i, spec in ipairs(tabs) do
		buildTab(spec, contents[i])
	end

	local resizeGrip = createResizeGrip()
	Skin.OnChanged(function() ns.RefreshAll() end)

	local minimized = false
	local expandedWidth, expandedHeight
	local function setMinimized(min)
		local right, top = mainFrame:GetRight(), mainFrame:GetTop()
		if right and top then
			mainFrame:ClearAllPoints()
			mainFrame:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right, top)
			savePosition()
		end
		minimized = min
		mainFrame.isMinimized = min
		mainFrame:SetResizable(not min)
		resizeGrip:SetShown(not min)
		for _, tab in ipairs(tabButtons) do
			tab:SetShown(not min)
		end
		layoutViewBar()
		footerBand:SetShown(not min)
		if footerBand.grain then
			footerBand.grain:SetShown(not min)
		end
		mainFrame.footer:SetShown(not min)
		mainFrame.footerData:SetShown(not min and ns.Journal.Available())
		if min then
			expandedWidth, expandedHeight = mainFrame:GetSize()
			for _, content in ipairs(contents) do
				content:Hide()
			end
			mainFrame:SetSize(MINIMIZED_WIDTH, skinned and SKINNED_MINIMIZED_HEIGHT or MINIMIZED_HEIGHT)
			ns.SetSign(minimizeButton, "+")
		else
			mainFrame:SetSize(expandedWidth or MIN_WIDTH, expandedHeight or MIN_HEIGHT)
			selectTab(mainFrame.selectedTab or 1)
			ns.SetSign(minimizeButton, "_")
		end
	end
	minimizeButton:SetScript("OnClick", function() setMinimized(not minimized) end)
	mainFrame.SetMinimized = setMinimized

	mainFrame:SetScript("OnShow", function()
		ns.viewingKey = nil
		if not minimized then
			selectTab(mainFrame.selectedTab or 1)
		end
		ns.OfferTourOnce()
	end)
end

function ns.SetMainWindowScale(scale)
	ns.GetSettings().uiScale = scale
	if mainFrame and ns.SetScaleKeepingTopLeft(mainFrame, scale) then
		savePosition()
	end
end

function ns.MainFrameBuilt()
	return mainFrame ~= nil
end

function ns.EnsureMainFrame()
	if not mainFrame then
		createMainFrame()
	end
	return mainFrame
end

function ns.IsMainWindowShown()
	return mainFrame ~= nil and mainFrame:IsShown() and not mainFrame.isMinimized
end

function ns.ToggleMainWindow()
	local f = ns.EnsureMainFrame()
	f:SetShown(not f:IsShown())
end

function ns.ShowMainWindow()
	ns.EnsureMainFrame():Show()
end

local function goToTab(id)
	ns.EnsureMainFrame()
	local index = tabIndex[id]
	if not index then
		return false
	end
	mainFrame:Show()
	if mainFrame.isMinimized then
		mainFrame.SetMinimized(false)
	end
	if mainFrame.selectedTab ~= index then
		setTab(index)
	end
	return true
end

function ns.SelectDungeonsTab() goToTab("dungeons") end
function ns.SelectRosterTab() goToTab("roster") end
function ns.SelectPartyTab() goToTab("party") end
function ns.SelectOptionsTab() goToTab("options") end
function ns.SelectAboutTab() goToTab("about") end

-- the character every per-character tab answers for: nil is the one logged in. A forgotten or hidden one drops back to you
function ns.ViewingCharacter()
	local key = ns.viewingKey
	if not key or ns.Characters.IsCurrent(key) then
		return nil
	end
	local snapshot = ns.Characters.Get(key)
	if not snapshot or ns.GetSettings().rosterHidden[key] then
		ns.viewingKey = nil
		return nil
	end
	return snapshot
end

function ns.SetViewing(key)
	ns.viewingKey = (key and not ns.Characters.IsCurrent(key)) and key or nil
	ns.RefreshAll()
end

-- a Roster cell: that character's view of that dungeon
function ns.ViewDungeonAs(key, dungeonName)
	goToTab("dungeons")
	ns.selectedDungeon, ns.openedElsewhere = dungeonName, true
	ns.SetViewing(key)
end

function ns.SelectMainTab(id)
	return goToTab(id)
end

local refreshPending = false

local function refreshAllNow()
	refreshPending = false
	if ns.RefreshGuideWindow then
		ns.RefreshGuideWindow()
	end
	if not ns.IsMainWindowShown() then
		return
	end
	if ns.RefreshDungeonList then
		ns.RefreshDungeonList()
	end
	if ns.RefreshDungeonDetail then
		ns.RefreshDungeonDetail()
	end
	if ns.RefreshRoster then
		ns.RefreshRoster()
	end
	if ns.RefreshParty then
		ns.RefreshParty()
	end
	refreshPluginTabs()
	layoutViewBar()
	ns.RefreshFooter()
end

-- coalesced: QUEST_LOG_UPDATE fires in bursts
function ns.RefreshAll()
	if refreshPending then
		return
	end
	refreshPending = true
	C_Timer.After(0.1, refreshAllNow)
end
