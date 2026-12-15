local ns = WorthPreparing

-- The Mini Panel: a small window that stays up while Guide Me runs: the next stop, where, and how far.
-- The X hides it for the rest of that trip; /wprep guide brings it back.
-- When Guide Me has nothing to show (paused inside a dungeon, or not running), add-ons' pieces
-- (UI/API.lua RegisterGuidePanel) stack in it instead, in the player's order (UI/MiniPanel.lua), at one shared size.
local frame
local dismissed -- the dungeon whose trip you closed it for
local panelDismissed -- the instance you closed a borrowed window in
local holders = {}
local MIN_W, MIN_H, MAX_W, MAX_H = 290, 110, 700, 400
local PANEL_MAX_H = 600
local MP = ns.MiniPanel
local TOP = MP.TOP

-- lent: the pieces' shared size, else Guide Me's own
local function savedSize(lent)
	local settings = ns.GetSettings()
	if lent then
		local size = settings.miniPanelSize
		if type(size) ~= "table" then
			-- 0.4 kept one per add-on
			local sizes = type(settings.guideWindowSizes) == "table" and settings.guideWindowSizes
			size = sizes and (sizes.loot or select(2, next(sizes)))
		end
		return math.max(MIN_W, size and size.w or 320), math.max(MIN_H, size and size.h or 210)
	end
	local size = settings.guideWindowSize
	return math.max(MIN_W, size and size.w or 300), size and size.h or 128
end

function ns.MiniPanelSize()
	return savedSize(true)
end

local function saveSize(lent, w, h)
	local settings = ns.GetSettings()
	local size = { w = math.floor(w + 0.5), h = math.floor(h + 0.5) }
	if lent then
		settings.miniPanelSize = size
	else
		settings.guideWindowSize = size
	end
end

local function inCombat()
	return InCombatLockdown ~= nil and InCombatLockdown()
end

-- never shown, moved or resized mid-fight: try again when it ends
local waiting = CreateFrame("Frame")
waiting:SetScript("OnEvent", function(self)
	self:UnregisterEvent("PLAYER_REGEN_ENABLED")
	ns.RefreshGuideWindow()
end)
local function afterCombat()
	waiting:RegisterEvent("PLAYER_REGEN_ENABLED")
end

-- keeps the top-left corner where it is
local function setSize(w, h)
	local cw, ch = frame:GetSize()
	if math.abs((cw or 0) - w) < 0.5 and math.abs((ch or 0) - h) < 0.5 then
		return
	end
	if inCombat() then
		afterCombat()
		return
	end
	local left, top = frame:GetLeft(), frame:GetTop()
	frame:SetSize(w, h)
	if left and top then
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
	end
end

StaticPopupDialogs["WPREP_START_OVER"] = {
	text = "Start this dungeon over?\n\nAdd-ons that keep track of this run, like Worth Preparing: Loot, begin a new one. "
		.. "Use it when the dungeon was reset and they didn't notice.",
	button1 = "Start over",
	button2 = "Cancel",
	OnAccept = function()
		if ns.API.StartOver() > 0 then
			ns.Print("Started this dungeon over.")
		end
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

-- the button and /wprep startover: asks first, a misclick would split a run in two
function ns.AskStartOver()
	if #(ns.startOvers or {}) == 0 then
		ns.Print("None of your add-ons keeps track of runs, so there's nothing to start over.")
		return
	end
	if inCombat() then
		ns.Print("Not during a fight. Try again once it's over.")
		return
	end
	StaticPopup_Show("WPREP_START_OVER")
end

-- top left: only inside a dungeon, with an add-on to tell; greyed out mid-fight, never shown or hidden then
local combatWatch
local function startOverEnabled(on)
	frame.startOver:SetEnabled(on)
	frame.startOver.arrow:SetDesaturated(not on or frame.startOver.arrow.plain)
	frame.startOver.arrow:SetAlpha(on and 1 or 0.5)
end

local function updateStartOver()
	if inCombat() then
		afterCombat()
		return
	end
	local want = #(ns.startOvers or {}) > 0 and #(ns.Journal.DungeonsForInstance()) > 0
	frame.startOver:SetShown(want)
	startOverEnabled(true)
	if not combatWatch then
		combatWatch = CreateFrame("Frame")
		combatWatch:SetScript("OnEvent", function(_, event)
			if frame then
				startOverEnabled(event == "PLAYER_REGEN_ENABLED")
			end
		end)
	end
	if want then
		combatWatch:RegisterEvent("PLAYER_REGEN_DISABLED")
		combatWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
	else
		combatWatch:UnregisterEvent("PLAYER_REGEN_DISABLED")
		combatWatch:UnregisterEvent("PLAYER_REGEN_ENABLED")
	end
end

local function showFrame()
	updateStartOver()
	if frame:IsShown() then
		return
	end
	if inCombat() then
		afterCombat()
		return
	end
	frame:Show()
end

local function currentPlace()
	local ok, name, instanceType = pcall(GetInstanceInfo)
	return ok and (instanceType == "party" or instanceType == "raid") and name or nil
end

-- an add-on's error shows once, then that panel stays out of the window
local function guarded(panel, fn, ...)
	local args = { ... }
	local ok, result = xpcall(function() return fn(unpack(args)) end, geterrorhandler and geterrorhandler() or print)
	if not ok then
		panel.broken = true
		return nil
	end
	return result
end

-- the pieces that get the window now, in order, if Guide Me has nothing to show
local function lenders()
	if MP.Off() or (ns.Guide.Active() and not ns.Guide.Paused()) then
		return nil
	end
	local out
	for _, piece in ipairs(MP.Pieces()) do
		if not piece.broken and not MP.Hidden(piece.id) and guarded(piece, piece.wants) then
			out = out or {}
			out[#out + 1] = piece
		end
	end
	return out
end

local function chromeH()
	return TOP + (frame.guiding and MP.NOTE_BOTTOM or MP.BOTTOM)
end

-- the least the lent window can be, and whether a section takes what's left (strips alone fit exactly)
local function lentNeeds()
	local _, _, needed, flexes = MP.Layout(frame.pieces)
	return needed + chromeH(), flexes
end

local function lentHeight(want)
	local need, flexes = lentNeeds()
	return flexes and math.max(want, need) or need
end

-- each piece's holder down the window, with a line between; a holder may be protected, so never mid-fight
local function layoutPieces()
	if not frame or not frame.pieces or frame.isFolded then
		return
	end
	if inCombat() then
		afterCombat()
		return
	end
	local spots, dividers = MP.Layout(frame.pieces, frame:GetHeight() - chromeH())
	local showing = {}
	for i, piece in ipairs(frame.pieces) do
		local holder, spot = holders[piece.id], spots[i]
		if holder then
			showing[holder] = true
			if holder.spotTop ~= spot.top or holder.spotH ~= spot.height then
				holder:ClearAllPoints()
				holder:SetPoint("TOPLEFT", 10, -(TOP + spot.top))
				holder:SetPoint("TOPRIGHT", -10, -(TOP + spot.top))
				holder:SetHeight(math.max(1, spot.height))
				holder.spotTop, holder.spotH = spot.top, spot.height
			end
		end
	end
	for _, holder in pairs(holders) do
		holder:SetShown(showing[holder] == true)
	end
	MP.PlaceDividers(frame, frame.lineHost, frame.lines, dividers)
end

-- the height the text needs at the window's current width (wrapping included)
local function contentHeight()
	local travelH = (frame.travel:GetText() or "") ~= "" and (frame.travel:GetStringHeight() + 4) or 0
	local countsH = (frame.counts:GetText() or "") ~= "" and (frame.counts:GetStringHeight() + 3) or 0
	return 44 + frame.progress:GetStringHeight() + 5 + frame.next:GetStringHeight() + 4
		+ countsH + frame.where:GetStringHeight() + travelH + 46
end

-- bottom-right corner: drag to resize, remembered; never smaller than its text
local function createGrip()
	local grip = CreateFrame("Button", nil, frame)
	frame.grip = grip
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -4, 4)
	grip:SetNormalTexture("Interface/ChatFrame/UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface/ChatFrame/UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface/ChatFrame/UI-ChatIM-SizeGrabber-Down")
	ns.Skin.ResizeGrip(grip)
	local startX, startY, startW, startH
	local function onResize()
		local scale = frame:GetEffectiveScale()
		local x, y = GetCursorPosition()
		x, y = x / scale, y / scale
		frame:SetWidth(math.max(MIN_W, math.min(MAX_W, startW + (x - startX))))
		-- the new width rewraps the text first, then the height can't go under it
		grip.wantH = math.max(MIN_H, math.min(frame.pieces and PANEL_MAX_H or MAX_H, startH - (y - startY)))
		if frame.pieces then
			frame:SetHeight(lentHeight(grip.wantH))
			layoutPieces()
		else
			frame:SetHeight(math.max(grip.wantH, contentHeight()))
		end
	end
	grip:SetScript("OnMouseDown", function(self)
		if inCombat() and frame:IsProtected() then
			return
		end
		grip.dragging = true
		local left, top = frame:GetLeft(), frame:GetTop()
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
		local scale = frame:GetEffectiveScale()
		local x, y = GetCursorPosition()
		startX, startY = x / scale, y / scale
		startW, startH = frame:GetSize()
		self:SetScript("OnUpdate", onResize)
	end)
	grip:SetScript("OnMouseUp", function(self)
		if not grip.dragging then
			return
		end
		grip.dragging = nil
		self:SetScript("OnUpdate", nil)
		-- the height you dragged to, not what the text stretched it to
		local w, h = frame:GetWidth(), grip.wantH or frame:GetHeight()
		saveSize(frame.pieces ~= nil, w, h)
		ns.SavePopupPosition(frame, "guideWindow")
		ns.RefreshGuideWindow()
	end)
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

local function setColor(fs, color)
	fs:SetTextColor(color[1], color[2], color[3])
end

local function whereLine()
	local plan = ns.Guide.Plan()
	local stop = plan and plan.stops[1]
	if not stop then
		return ""
	end
	if stop.arrive then
		return "Stop Guide if you're not running it now."
	end
	local where = stop.spot.label or ns.Waypoints.ZoneName(stop.spot)
	local distance = formatDistance(ns.Waypoints.Distance(stop.spot))
	local parts = {}
	if where and where ~= "" then
		parts[#parts + 1] = ns.Clean(where)
	end
	if distance then
		parts[#parts + 1] = distance
	end
	return table.concat(parts, "  \194\183  ")
end

-- one line per objective left; "where" sits under them, or under the title when there are none
local function setCounts(lines)
	frame.counts:SetText(lines and table.concat(lines, "\n") or "")
	frame.where:ClearAllPoints()
	frame.where:SetPoint("TOPLEFT", lines and frame.counts or frame.next, "BOTTOMLEFT", 0, lines and -3 or -4)
	frame.where:SetPoint("RIGHT", -18, 0)
end

-- Shortest Path Forever's own words for the travel ahead ("Take the flight path to ..."), when it's
-- routing this guide and there's more to it than the last walk
local function travelLine()
	local spf = _G.ShortestPathForever
	local api = type(spf) == "table" and type(spf.API) == "table" and spf.API
	if not (api and api.Journey) then
		return ""
	end
	local ok, journey = pcall(api.Journey)
	local legs = ok and type(journey) == "table" and journey.owner == "WorthPreparing" and journey.legs
	if not (type(legs) == "table" and legs[2] and type(legs[1].text) == "string") then
		return ""
	end
	local function clean(text)
		return (tostring(text):gsub("%.$", ""))
	end
	return "Now: " .. clean(legs[1].text) .. (type(legs[2].text) == "string" and ("\nThen: " .. clean(legs[2].text)) or "")
end

local MARK_DONE = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t "
local MARK_OPEN = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:12|t "

-- the quest's objective, each part with your progress, where it's handed in and any note on the spot
local function stopTooltip(self)
	local plan = ns.Guide.Plan()
	local stop = plan and plan.stops[1]
	if not stop or ns.Guide.Paused() or frame.owner then
		return
	end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(ns.Clean(stop.title), 1, 1, 1, 1, true)
	local details = ns.Guide.StopDetails(stop)
	if details and type(details.objective) == "string" then
		GameTooltip:AddLine(ns.Clean(details.objective), 1, 0.82, 0, true)
	end
	local list = stop.questID and stop.kind ~= "pickup" and ns.Journal.Objectives(stop.questID)
	if list then
		GameTooltip:AddLine(" ")
		for _, o in ipairs(list) do
			if o.done then
				GameTooltip:AddLine(MARK_DONE .. o.text, 0.55, 0.55, 0.55, true)
			else
				GameTooltip:AddLine(MARK_OPEN .. o.text, 1, 1, 1, true)
			end
		end
	end
	if details and type(details.turnin) == "string" and stop.kind ~= "turnin" then
		GameTooltip:AddLine("Ends: " .. ns.Clean(details.turnin), 0.8, 0.8, 0.8, true)
	end
	if type(stop.spot.detail) == "string" and stop.spot.detail ~= "" then
		GameTooltip:AddLine(ns.Clean(stop.spot.detail), 0.7, 0.7, 0.7, true)
	end
	GameTooltip:Show()
end

local function build()
	frame = ns.CreatePopupFrame("WPrepGuideFrame", savedSize(), select(2, savedSize()), "Guide Me", "guideWindow")
	local settings = ns.GetSettings()
	frame:SetScale(settings.guideScale or 1)
	frame:SetAlpha(settings.guideAlpha or 1)
	-- saved spots are in the window's own scale, so scale first
	ns.RestorePopupPosition(frame, "guideWindow", "TOP", "TOP", 280, -70)
	-- stays up while you play: not closed by Escape, and under dialogs
	for i = #UISpecialFrames, 1, -1 do
		if UISpecialFrames[i] == "WPrepGuideFrame" then
			table.remove(UISpecialFrames, i)
		end
	end
	frame:SetFrameStrata("MEDIUM")

	frame.progress = ns.CreateLabel(frame, "", "GameFontDisableSmall")
	frame.progress:SetPoint("TOPLEFT", 18, -44)
	frame.progress:SetPoint("RIGHT", -18, 0)

	-- what kind of stop: ! pick up, ? turn in, a bag to collect, a map to go and do, the door
	-- on its own frame: the skins fade textures sitting on the window itself
	local iconHolder = CreateFrame("Frame", nil, frame)
	frame.iconHolder = iconHolder
	iconHolder:SetSize(18, 18)
	iconHolder:SetPoint("TOPLEFT", frame.progress, "BOTTOMLEFT", 0, -4)
	frame.icon = iconHolder:CreateTexture(nil, "ARTWORK")
	frame.icon:SetAllPoints()

	frame.next = ns.CreateLabel(frame, "", "GameFontHighlight")
	frame.next:SetPoint("TOPLEFT", iconHolder, "TOPRIGHT", 6, -1)
	frame.next:SetPoint("RIGHT", -18, 0)
	frame.next:SetWordWrap(true)

	frame.counts = ns.CreateLabel(frame, "", "GameFontHighlightSmall")
	frame.counts:SetPoint("TOPLEFT", frame.next, "BOTTOMLEFT", 0, -3)
	frame.counts:SetPoint("RIGHT", -18, 0)
	frame.counts:SetWordWrap(true)
	frame.counts:SetTextColor(1, 0.82, 0)

	frame.where = ns.CreateLabel(frame, "", "GameFontHighlightSmall")
	frame.where:SetPoint("TOPLEFT", frame.next, "BOTTOMLEFT", 0, -4)
	frame.where:SetPoint("RIGHT", -18, 0)
	frame.where:SetWordWrap(true)

	-- hover over the stop for its details; clicks pass through so the window still drags
	frame.hover = CreateFrame("Frame", nil, frame)
	frame.hover:SetPoint("TOPLEFT", iconHolder, "TOPLEFT", 0, 0)
	frame.hover:SetPoint("BOTTOMRIGHT", frame.where, "BOTTOMRIGHT", 0, 0)
	if frame.hover.SetMouseClickEnabled then
		frame.hover:SetMouseMotionEnabled(true)
		frame.hover:SetMouseClickEnabled(false)
	else
		frame.hover:EnableMouse(true)
	end
	frame.hover:SetScript("OnEnter", stopTooltip)
	frame.hover:SetScript("OnLeave", function() GameTooltip:Hide() end)

	frame.travel = ns.CreateLabel(frame, "", "GameFontHighlightSmall")
	frame.travel:SetPoint("TOPLEFT", frame.where, "BOTTOMLEFT", 0, -4)
	frame.travel:SetPoint("RIGHT", -18, 0)
	frame.travel:SetWordWrap(true)
	frame.travel:SetTextColor(0.55, 0.8, 1)

	frame.map = ns.CreateButton(frame, "Map", 56, 20, function()
		local plan = ns.Guide.Plan()
		local stop = plan and plan.stops[1]
		if stop then
			ns.Waypoints.OpenMap(stop.spot)
		end
	end, "Opens the map at this stop.")
	frame.map:SetPoint("BOTTOMLEFT", 16, 14)

	frame.open = ns.CreateButton(frame, "Open", 56, 20, function()
		local name = ns.Guide.Active()
		if name then
			ns.SelectDungeonsTab()
			ns.SelectDungeon(name)
		end
	end, "Opens it in Worth Preparing.")
	frame.open:SetPoint("LEFT", frame.map, "RIGHT", 6, 0)

	frame.stop = ns.CreateButton(frame, "Stop", 56, 20, function()
		ns.Guide.Stop()
	end, "Stops Guide Me. Start it again from its page.")
	frame.stop:SetPoint("BOTTOMRIGHT", -24, 14)

	frame.skip = ns.CreateButton(frame, "Skip", 56, 20, function()
		ns.Guide.SkipNext()
	end, "Leaves this stop's quest out of this trip (its later steps and turn-in too) and moves on. "
		.. "The dungeon still counts it as missing. Undo skip brings it back.")
	frame.skip:SetPoint("RIGHT", frame.stop, "LEFT", -6, 0)

	frame.undo = ns.CreateButton(frame, "Undo skip", 74, 18, function()
		ns.Guide.UndoSkips()
	end, "Puts every quest you skipped this trip back in.")
	frame.undo:SetPoint("TOPRIGHT", -16, -40)
	frame.undo:Hide()
	createGrip()

	-- the main window's "_": down to the title bar, "+" brings it back
	frame.minimize = ns.CreateButton(frame, "_", 20, 18, function() ns.ToggleGuideMinimized() end,
		"Tuck it away: just the title bar stays. Click again to bring it back.")
	frame.minimize:SetPoint("RIGHT", frame.close, "LEFT", -4, 0)
	ns.SetSign(frame.minimize, "_")

	frame.startOver = ns.CreateButton(frame, "", 20, 18, function() ns.AskStartOver() end,
		"Start this dungeon over\n\nUse it when the dungeon was reset and your add-ons didn't notice.")
	frame.startOver:SetPoint("TOP", frame.minimize, "TOP")
	frame.startOver:SetPoint("LEFT", frame, "LEFT", 10, 0)
	frame.startOver.arrow = frame.startOver:CreateTexture(nil, "OVERLAY")
	frame.startOver.arrow:SetTexture("Interface\\Buttons\\UI-RefreshButton")
	frame.startOver.arrow:SetSize(12, 12)
	frame.startOver.arrow:SetPoint("CENTER")
	-- Blizzard's gold arrow: grey under Dark and EllesmereUI, like their other title buttons
	frame.startOver.arrow.plain = ns.Skin.Theme() ~= "default"
	frame.startOver.arrow:SetDesaturated(frame.startOver.arrow.plain)
	frame.startOver:Hide()

	frame.lineHost = CreateFrame("Frame", nil, frame)
	frame.lineHost:SetAllPoints()
	frame.lines = {}

	-- "Guide Me is paused in here, showing loot instead"
	frame.note = ns.CreateLabel(frame, "", "GameFontDisableSmall")
	frame.note:SetPoint("BOTTOMLEFT", 12, 8)
	frame.note:SetPoint("RIGHT", -22, 0)
	frame.note:SetWordWrap(false)
	frame.note:Hide()

	frame:HookScript("OnHide", function()
		if not frame.hiding and frame.owner then
			panelDismissed = currentPlace() or true
			ns.RefreshAll()
		elseif not frame.hiding then
			dismissed = ns.Guide.Active()
			-- the main window offers it back
			ns.RefreshAll()
		end
	end)

	-- distance changes as you move
	local elapsed = 0
	frame:SetScript("OnUpdate", function(_, dt)
		elapsed = elapsed + dt
		if elapsed >= 0.5 then
			elapsed = 0
			if not frame.owner and ns.Guide.Active() and not ns.Guide.Paused() then
				frame.where:SetText(whereLine())
				local travel = travelLine()
				if travel ~= (frame.travel:GetText() or "") then
					frame.travel:SetText(travel)
					ns.RefreshGuideWindow()
				end
			end
		end
	end)
end

local function hide()
	if frame and frame:IsShown() and inCombat() then
		afterCombat()
		return
	end
	if frame and frame:IsShown() then
		frame.hiding = true
		frame:Hide()
		frame.hiding = false
	end
	if combatWatch then
		combatWatch:UnregisterEvent("PLAYER_REGEN_DISABLED")
		combatWatch:UnregisterEvent("PLAYER_REGEN_ENABLED")
	end
end

local GUIDE_PARTS = { "progress", "iconHolder", "next", "counts", "where", "hover", "travel", "map", "open", "stop", "skip", "undo" }

local function showGuideParts(shown)
	for _, key in ipairs(GUIDE_PARTS) do
		if not shown then
			frame[key]:Hide()
		elseif key ~= "undo" and key ~= "map" and key ~= "skip" then
			frame[key]:Show()
		end
	end
end

-- folded: the title bar and its buttons only
local FOLDED_H = 40

local function folded()
	return ns.GetSettings().guideWindowMinimized == true
end

local function fold()
	showGuideParts(false)
	frame.note:Hide()
	frame.grip:Hide()
	if inCombat() then
		afterCombat()
	else
		for _, holder in pairs(holders) do
			holder:Hide()
		end
		for _, line in ipairs(frame.lines) do
			line:Hide()
		end
	end
	ns.SetSign(frame.minimize, "+")
	frame.isFolded = true
	setSize(frame:GetWidth() or (savedSize(frame.pieces ~= nil)), FOLDED_H)
end

local function unfold()
	ns.SetSign(frame.minimize, "_")
	frame.grip:Show()
	frame.isFolded = false
end

-- "loot", "loot and run times", "loot, run times and notes"
local function joinLabels(pieces)
	local labels = {}
	for i, piece in ipairs(pieces) do
		labels[i] = piece.label
	end
	if #labels < 2 then
		return labels[1] or ""
	end
	return table.concat(labels, ", ", 1, #labels - 1) .. " and " .. labels[#labels]
end

-- the first piece's title that gives one, else its name
local function lentTitle(pieces)
	for _, piece in ipairs(pieces) do
		local title = piece.title and guarded(piece, piece.title)
		if type(title) == "string" and title ~= "" then
			return title
		end
	end
	return MP.NameOf(pieces[1])
end

-- false when every piece failed to build: Guide Me keeps the window
local function showPieces(pieces, guiding)
	if not frame then
		build()
	end
	for _, piece in ipairs(pieces) do
		if not holders[piece.id] then
			local holder = CreateFrame("Frame", nil, frame)
			holder:SetPoint("TOPLEFT", 10, -TOP)
			holder:SetPoint("BOTTOMRIGHT", -10, MP.BOTTOM)
			holders[piece.id] = holder
			guarded(piece, piece.build, holder)
		end
	end
	local built = {}
	for _, piece in ipairs(pieces) do
		if not piece.broken then
			built[#built + 1] = piece
		end
	end
	if #built == 0 then
		return false
	end
	pieces = built
	local entering = frame.pieces == nil
	frame.pieces = pieces
	frame.owner = pieces[1].id
	frame.guiding = guiding
	showGuideParts(false)
	local wasFolded = frame.isFolded
	frame.title:SetText(lentTitle(pieces))
	if folded() then
		fold()
		showFrame()
		return true
	elseif wasFolded then
		unfold()
	end
	frame.note:SetShown(guiding)
	frame.note:SetText(guiding and ("Guide Me is paused in here, showing " .. joinLabels(pieces) .. " instead.") or "")
	for _, piece in ipairs(pieces) do
		if piece.refresh and not piece.broken then
			guarded(piece, piece.refresh, holders[piece.id])
		end
	end
	-- your size, taller if the pieces need it; mid-drag the grip has it
	if not frame.grip.dragging then
		local w, h = savedSize(true)
		if not (entering or wasFolded or not frame:IsShown()) then
			w = frame:GetWidth() or w
		end
		setSize(w, lentHeight(h))
	end
	layoutPieces()
	showFrame()
	return true
end

-- scaling moves the window, so it waits out combat like a resize
local function applyScale()
	local scale = ns.GetSettings().guideScale or 1
	if math.abs(frame:GetScale() - scale) < 0.001 then
		return
	end
	if inCombat() then
		afterCombat()
		return
	end
	if ns.SetScaleKeepingTopLeft(frame, scale) then
		ns.SavePopupPosition(frame, "guideWindow")
	end
end

function ns.SetGuideWindowScale(scale)
	ns.GetSettings().guideScale = scale
	if frame then
		applyScale()
	end
end

function ns.SetGuideWindowAlpha(alpha)
	ns.GetSettings().guideAlpha = alpha
	if frame then
		frame:SetAlpha(alpha)
	end
end

function ns.RefreshGuideWindow()
	if frame then
		applyScale()
	end
	local active = ns.Guide.Active()
	if not active then
		dismissed = nil
	end
	local place = currentPlace()
	if panelDismissed and panelDismissed ~= place then
		panelDismissed = nil
	end
	local pieces = lenders()
	if pieces and panelDismissed == nil and showPieces(pieces, active ~= nil) then
		return
	end
	if frame and frame.pieces then
		-- handing the window back to Guide Me, or nothing to show
		frame.owner, frame.pieces, frame.guiding = nil, nil, nil
		if inCombat() then
			afterCombat()
		end
		frame.note:Hide()
		showGuideParts(true)
		if active then
			setSize(savedSize())
		end
	end
	-- a hand-back mid-fight left them up
	if frame and not inCombat() then
		for _, holder in pairs(holders) do
			if holder:IsShown() then
				holder:Hide()
			end
		end
		for _, line in ipairs(frame.lines) do
			line:Hide()
		end
	end
	if not active then
		hide()
		return
	end
	-- closed in here, whatever it was showing: closed for this visit
	if not ns.GetSettings().guideWindow or dismissed == active or (panelDismissed and ns.Guide.Paused()) then
		hide()
		return
	end
	if not frame then
		build()
	end
	frame.title:SetText(active)
	if folded() then
		fold()
		showFrame()
		return
	elseif frame.isFolded then
		unfold()
		showGuideParts(true)
	end
	local C = ns.COLORS
	local plan = ns.Guide.Plan()
	local stop = plan and plan.stops[1]
	frame.icon:SetShown(stop ~= nil and not ns.Guide.Paused())
	if stop then
		frame.icon:SetTexture(ns.Guide.StopIcon(stop))
	end
	if ns.Guide.Paused() then
		frame.progress:SetText("Paused")
		frame.next:SetText("You're in " .. ns.Guide.PausedIn() .. ". It carries on when you come out.")
		setColor(frame.next, C.inside)
		setCounts(nil)
		frame.where:SetText("")
		frame.travel:SetText("")
		frame.map:Hide()
		frame.skip:Hide()
	elseif not stop then
		frame.progress:SetText("")
		frame.next:SetText("Planning the route...")
		setColor(frame.next, { 1, 1, 1 })
		setCounts(nil)
		frame.where:SetText("")
		frame.travel:SetText("")
		frame.map:Hide()
		frame.skip:Hide()
	else
		local progress = ns.Guide.Progress()
		local trip = (plan.refined and #plan.stops > 1) and ("  \194\183  about " .. math.max(1, math.floor(plan.total / 60 + 0.5)) .. " min") or ""
		local skips = progress and progress.skipped > 0 and ("  \194\183  " .. progress.skipped .. " skipped") or ""
		frame.progress:SetText(progress and ("Stop " .. progress.index .. " of " .. progress.total .. trip .. skips) or "")
		if stop.arrive and not ns.Guide.ReadyForDoor() then
			frame.next:SetText("Next stop: the entrance (the rest is skipped)")
			setColor(frame.next, { 1, 1, 1 })
		elseif stop.arrive then
			frame.next:SetText("You're ready! Next stop: the entrance itself")
			setColor(frame.next, C.ready)
		else
			frame.next:SetText(ns.Clean(stop.title))
			setColor(frame.next, { 1, 1, 1 })
		end
		setCounts(ns.Guide.StopCounts(stop))
		frame.where:SetText(whereLine())
		frame.travel:SetText(stop.arrive and "" or travelLine())
		frame.map:Show()
		frame.skip:Show()
		frame.skip:SetEnabled(ns.Guide.CanSkip())
	end
	local progress = ns.Guide.Progress()
	frame.undo:SetShown(progress ~= nil and progress.skipped > 0)
	frame.progress:SetPoint("RIGHT", frame.undo:IsShown() and frame.undo or frame, frame.undo:IsShown() and "LEFT" or "RIGHT",
		frame.undo:IsShown() and -6 or -18, 0)
	if GameTooltip:IsOwned(frame.hover) then
		stopTooltip(frame.hover)
	end
	-- your size, taller only if the text needs it
	local wantW, wantH = savedSize()
	setSize(frame:GetWidth() or wantW, math.max(wantH, contentHeight()))
	showFrame()
end

function ns.ToggleGuideMinimized()
	local settings = ns.GetSettings()
	settings.guideWindowMinimized = not settings.guideWindowMinimized
	ns.RefreshGuideWindow()
end

-- for /wprep debug
function ns.GuideWindowState()
	return string.format("option %s, shown %s, closed for this trip %s, built %s, lent to %s, closed here %s, folded %s",
		tostring(ns.GetSettings().guideWindow), tostring(frame ~= nil and frame:IsShown()), tostring(dismissed), tostring(frame ~= nil),
		tostring(frame and frame.owner), tostring(panelDismissed), tostring(ns.GetSettings().guideWindowMinimized))
end

-- for /wprep debug: every piece in order, then what's showing and the size
function ns.MiniPanelState()
	local out = {}
	local showing = {}
	for _, piece in ipairs(frame and frame.pieces or {}) do
		showing[piece.id] = true
	end
	for i, piece in ipairs(MP.Pieces()) do
		local holder = holders[piece.id]
		out[i] = string.format("%s (%s, %s, order %s, %s%s%s%s)", piece.id, tostring(piece.addon), piece.legacy and "old-style" or piece.kind,
			tostring(piece.order), piece.kind == "strip" and ("height " .. piece.height) or ("min " .. piece.minHeight),
			MP.Hidden(piece.id) and ", hidden" or "", piece.broken and ", broken" or "",
			showing[piece.id] and (", showing at " .. math.floor((holder and holder:GetHeight() or 0) + 0.5)) or "")
	end
	local w, h = savedSize(true)
	return table.concat(out, "; "), string.format("saved size %dx%d, player's order %s", w, h,
		tostring(type(ns.GetSettings().miniPanel) == "table" and ns.GetSettings().miniPanel.order ~= nil))
end

-- closed while a guide runs: the main window offers it back
function ns.GuideWindowClosed()
	return ns.Guide.Active() ~= nil and not (frame and frame:IsShown())
end

-- /wprep guide, or the main window's button: back after you closed it
function ns.ShowGuideWindow()
	panelDismissed = nil
	if not ns.Guide.Active() then
		if lenders() then
			ns.RefreshGuideWindow()
			return
		end
		ns.Print("Guide Me isn't running. Start it from a dungeon or raid's page.")
		return
	end
	dismissed = nil
	-- asking for it is asking for it: turn the option back on
	ns.GetSettings().guideWindow = true
	ns.RefreshGuideWindow()
	ns.RefreshAll()
end
