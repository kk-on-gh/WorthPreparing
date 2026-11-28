local ns = WorthPreparing

-- A small window that stays up while Guide Me runs: the next stop, where, and how far.
-- The X hides it for the rest of that trip; /wprep guide brings it back.
local frame
local dismissed -- the dungeon whose trip you closed it for
local MIN_W, MIN_H, MAX_W, MAX_H = 290, 110, 700, 400

local function savedSize()
	local size = ns.GetSettings().guideWindowSize
	return math.max(MIN_W, size and size.w or 300), size and size.h or 128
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
		grip.wantH = math.max(MIN_H, math.min(MAX_H, startH - (y - startY)))
		frame:SetHeight(math.max(grip.wantH, contentHeight()))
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
		ns.GetSettings().guideWindowSize = { w = math.floor(w + 0.5), h = math.floor(h + 0.5) }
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

	frame:HookScript("OnHide", function()
		if not frame.hiding then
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
			if not ns.Guide.Paused() then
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
	if frame and frame:IsShown() then
		frame.hiding = true
		frame:Hide()
		frame.hiding = false
	end
end

function ns.RefreshGuideWindow()
	local active = ns.Guide.Active()
	if not active then
		dismissed = nil
		hide()
		return
	end
	if not ns.GetSettings().guideWindow or dismissed == active then
		hide()
		return
	end
	if not frame then
		build()
	end
	frame.title:SetText(active)
	local C = ns.COLORS
	local plan = ns.Guide.Plan()
	local stop = plan and plan.stops[1]
	frame.icon:SetShown(stop ~= nil and not ns.Guide.Paused())
	if stop then
		frame.icon:SetTexture(ns.Guide.StopIcon(stop))
	end
	if ns.Guide.Paused() then
		frame.progress:SetText("Paused")
		frame.next:SetText("You're inside. It carries on when you come out.")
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
	local _, wantH = savedSize()
	frame:SetHeight(math.max(wantH, contentHeight()))
	frame:Show()
end

-- for /wprep debug
function ns.GuideWindowState()
	return string.format("option %s, shown %s, closed for this trip %s, built %s",
		tostring(ns.GetSettings().guideWindow), tostring(frame ~= nil and frame:IsShown()), tostring(dismissed), tostring(frame ~= nil))
end

-- closed while a guide runs: the main window offers it back
function ns.GuideWindowClosed()
	return ns.Guide.Active() ~= nil and not (frame and frame:IsShown())
end

-- /wprep guide, or the main window's button: back after you closed it
function ns.ShowGuideWindow()
	if not ns.Guide.Active() then
		ns.Print("Guide Me isn't running. Start it from a dungeon's page.")
		return
	end
	dismissed = nil
	-- asking for it is asking for it: turn the option back on
	ns.GetSettings().guideWindow = true
	ns.RefreshGuideWindow()
	ns.RefreshAll()
end
