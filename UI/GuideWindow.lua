local ns = WorthPreparing

-- A small window that stays up while Guide Me runs: the next stop, where, and how far.
-- The X hides it for the rest of that trip; /wprep guide brings it back.
-- When Guide Me has nothing to show (paused inside a dungeon, or not running), an add-on's panel
-- (UI/API.lua RegisterGuidePanel) can borrow it, at its own saved size.
local frame
local dismissed -- the dungeon whose trip you closed it for
local panelDismissed -- the instance you closed a borrowed window in
local holders = {}
local MIN_W, MIN_H, MAX_W, MAX_H = 290, 110, 700, 400
local PANEL_MAX_H = 600

-- owner nil: Guide Me's own size; else that panel's
local function savedSize(owner)
	local settings = ns.GetSettings()
	if owner then
		local size = settings.guideWindowSizes and settings.guideWindowSizes[owner]
		return math.max(MIN_W, size and size.w or 320), math.max(MIN_H, size and size.h or 210)
	end
	local size = settings.guideWindowSize
	return math.max(MIN_W, size and size.w or 300), size and size.h or 128
end

local function saveSize(owner, w, h)
	local settings = ns.GetSettings()
	local size = { w = math.floor(w + 0.5), h = math.floor(h + 0.5) }
	if owner then
		settings.guideWindowSizes = settings.guideWindowSizes or {}
		settings.guideWindowSizes[owner] = size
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

local function showFrame()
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
	return ok and instanceType == "party" and name or nil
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

-- the panel that gets the window now, if Guide Me has nothing to show
local function lender()
	if ns.Guide.Active() and not ns.Guide.Paused() then
		return nil
	end
	for _, panel in ipairs(ns.guidePanels or {}) do
		if not panel.broken and guarded(panel, panel.wants) then
			return panel
		end
	end
end

-- the height the text needs at the window's current width (wrapping included)
local function contentHeight()
	local travelH = (frame.travel:GetText() or "") ~= "" and (frame.travel:GetStringHeight() + 4) or 0
	return 44 + frame.progress:GetStringHeight() + 5 + frame.next:GetStringHeight() + 4
		+ frame.where:GetStringHeight() + travelH + 46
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
		grip.wantH = math.max(MIN_H, math.min(frame.owner and PANEL_MAX_H or MAX_H, startH - (y - startY)))
		frame:SetHeight(frame.owner and grip.wantH or math.max(grip.wantH, contentHeight()))
	end
	grip:SetScript("OnMouseDown", function(self)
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
		self:SetScript("OnUpdate", nil)
		-- the height you dragged to, not what the text stretched it to
		local w, h = frame:GetWidth(), grip.wantH or frame:GetHeight()
		saveSize(frame.owner, w, h)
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

	frame.where = ns.CreateLabel(frame, "", "GameFontHighlightSmall")
	frame.where:SetPoint("TOPLEFT", frame.next, "BOTTOMLEFT", 0, -4)
	frame.where:SetPoint("RIGHT", -18, 0)
	frame.where:SetWordWrap(true)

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
	end, "Opens this dungeon in Worth Preparing.")
	frame.open:SetPoint("LEFT", frame.map, "RIGHT", 6, 0)

	frame.stop = ns.CreateButton(frame, "Stop", 56, 20, function()
		ns.Guide.Stop()
	end, "Stops Guide Me. Start it again from the dungeon's page.")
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
end

local GUIDE_PARTS = { "progress", "iconHolder", "next", "where", "travel", "map", "open", "stop", "skip", "undo" }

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
	end
	frame.minimize:SetText("+")
	frame.isFolded = true
	setSize(frame:GetWidth() or (savedSize(frame.owner)), FOLDED_H)
end

local function unfold()
	frame.minimize:SetText("_")
	frame.grip:Show()
	frame.isFolded = false
end

local function showPanel(panel, guiding)
	if not frame then
		build()
	end
	local switching = frame.owner ~= panel.id
	frame.owner = panel.id
	showGuideParts(false)
	local wasFolded = frame.isFolded
	if folded() then
		frame.owner = panel.id
		local title = panel.title and guarded(panel, panel.title)
		frame.title:SetText(type(title) == "string" and title or panel.label)
		fold()
		showFrame()
		return
	elseif wasFolded then
		unfold()
	end
	local holder = holders[panel.id]
	if not holder then
		holder = CreateFrame("Frame", nil, frame)
		holder:SetPoint("TOPLEFT", 10, -34)
		holder:SetPoint("BOTTOMRIGHT", -10, 8)
		holders[panel.id] = holder
		guarded(panel, panel.build, holder)
	end
	-- a panel may hold secure buttons: nothing of it moves or toggles mid-fight
	if not inCombat() then
		for id, other in pairs(holders) do
			other:SetShown(id == panel.id)
		end
		local bottom = guiding and 22 or 8
		if holder.bottom ~= bottom then
			holder:SetPoint("BOTTOMRIGHT", -10, bottom)
			holder.bottom = bottom
		end
	else
		afterCombat()
	end
	frame.note:SetShown(guiding)
	frame.note:SetText(guiding and ("Guide Me is paused in here, showing " .. panel.label .. " instead.") or "")
	local title = panel.title and guarded(panel, panel.title)
	frame.title:SetText(type(title) == "string" and title or panel.label)
	if panel.refresh then
		guarded(panel, panel.refresh, holder)
	end
	if switching or wasFolded or not frame:IsShown() then
		setSize(savedSize(panel.id))
	end
	showFrame()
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
	local panel = lender()
	if panel and panelDismissed == nil then
		showPanel(panel, active ~= nil)
		return
	end
	if frame and frame.owner then
		-- handing the window back to Guide Me, or nothing to show
		frame.owner = nil
		if inCombat() then
			afterCombat()
		else
			for _, holder in pairs(holders) do
				holder:Hide()
			end
		end
		frame.note:Hide()
		showGuideParts(true)
		if active then
			setSize(savedSize())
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
		frame.where:SetText("")
		frame.travel:SetText("")
		frame.map:Hide()
		frame.skip:Hide()
	elseif not stop then
		frame.progress:SetText("")
		frame.next:SetText("Planning the route...")
		setColor(frame.next, { 1, 1, 1 })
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

-- closed while a guide runs: the main window offers it back
function ns.GuideWindowClosed()
	return ns.Guide.Active() ~= nil and not (frame and frame:IsShown())
end

-- /wprep guide, or the main window's button: back after you closed it
function ns.ShowGuideWindow()
	panelDismissed = nil
	if not ns.Guide.Active() then
		if lender() then
			ns.RefreshGuideWindow()
			return
		end
		ns.Print("Guide Me isn't running. Start it from a dungeon's page.")
		return
	end
	dismissed = nil
	-- asking for it is asking for it: turn the option back on
	ns.GetSettings().guideWindow = true
	ns.RefreshGuideWindow()
	ns.RefreshAll()
end
