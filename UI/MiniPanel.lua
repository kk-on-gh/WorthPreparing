local ns = WorthPreparing
local Skin = ns.Skin

-- The Mini Panel: Guide Me's small window and the pieces add-ons lend it (UI/API.lua RegisterGuidePanel).
-- Here: the player's order and hiding over each piece's default, the stacking shared by the window
-- (UI/GuideWindow.lua) and the arranger in Options, and the arranger.
local MP = {}
ns.MiniPanel = MP

MP.TOP = 34
MP.BOTTOM = 8
MP.NOTE_BOTTOM = 22
local PAD = 6 -- under Default's taller title
local GAP = 4 -- each side of a divider
local DIVIDER = GAP * 2 + 1
local COLLAPSED_H = 20

local listeners = {}

local function changed()
	for _, fn in ipairs(listeners) do
		pcall(fn)
	end
	if ns.RefreshGuideWindow then
		ns.RefreshGuideWindow()
	end
end

local function prefs(create)
	local settings = ns.GetSettings()
	if create and type(settings.miniPanel) ~= "table" then
		settings.miniPanel = {}
	end
	return type(settings.miniPanel) == "table" and settings.miniPanel or {}
end

local function tidy()
	local p = ns.GetSettings().miniPanel
	if type(p) == "table" and p.order == nil and p.hidden == nil then
		ns.GetSettings().miniPanel = nil
	end
end

local function defaultLess(a, b)
	if a.order ~= b.order then
		return a.order < b.order
	end
	if (a.addon or "") ~= (b.addon or "") then
		return (a.addon or "") < (b.addon or "")
	end
	return a.id < b.id
end

-- the saved order, unregistered ids kept in their slots; a piece it doesn't know goes before the first listed
-- piece that defaults after it
local function fullOrder()
	local byID = {}
	for _, piece in ipairs(ns.guidePanels or {}) do
		byID[piece.id] = piece
	end
	local list, known = {}, {}
	local saved = prefs().order
	if type(saved) == "table" then
		for _, id in ipairs(saved) do
			if type(id) == "string" and not known[id] then
				known[id] = true
				list[#list + 1] = id
			end
		end
	end
	local fresh = {}
	for _, piece in ipairs(ns.guidePanels or {}) do
		if not known[piece.id] then
			fresh[#fresh + 1] = piece
		end
	end
	table.sort(fresh, defaultLess)
	for _, piece in ipairs(fresh) do
		local at = #list + 1
		for i, id in ipairs(list) do
			if byID[id] and defaultLess(piece, byID[id]) then
				at = i
				break
			end
		end
		table.insert(list, at, piece.id)
	end
	return list, byID
end

-- every registered piece, in the player's order
function MP.Pieces()
	local list, byID = fullOrder()
	local out = {}
	for _, id in ipairs(list) do
		if byID[id] then
			out[#out + 1] = byID[id]
		end
	end
	return out
end

function MP.Hidden(id)
	local hidden = prefs().hidden
	return type(hidden) == "table" and hidden[id] == true
end

function MP.SetHidden(id, hidden)
	local p = prefs(true)
	p.hidden = type(p.hidden) == "table" and p.hidden or {}
	p.hidden[id] = hidden and true or nil
	if next(p.hidden) == nil then
		p.hidden = nil
	end
	tidy()
	changed()
end

-- ids: the registered pieces in their new order, each once
function MP.SetOrder(ids)
	local list, byID = fullOrder()
	local count, seen = 0, {}
	for _ in pairs(byID) do
		count = count + 1
	end
	for _, id in ipairs(ids) do
		if not byID[id] or seen[id] then
			return
		end
		seen[id] = true
	end
	if #ids ~= count then
		return
	end
	local k = 0
	local stray = false
	for i, id in ipairs(list) do
		if byID[id] then
			k = k + 1
			list[i] = ids[k]
		else
			stray = true
		end
	end
	local default = {}
	for _, piece in ipairs(ns.guidePanels or {}) do
		default[#default + 1] = piece
	end
	table.sort(default, defaultLess)
	local same = not stray
	for i, piece in ipairs(default) do
		same = same and list[i] == piece.id
	end
	-- only what the player changed
	prefs(true).order = not same and list or nil
	tidy()
	changed()
end

function MP.Customized()
	return ns.GetSettings().miniPanel ~= nil
end

-- the player's switch for every add-on piece at once; Guide Me's own window has its own (settings.guideWindow)
function MP.Off()
	return ns.GetSettings().miniPanelOff == true
end

function MP.SetOff(off)
	ns.GetSettings().miniPanelOff = off and true or false
	changed()
end

function MP.Reset()
	ns.GetSettings().miniPanel = nil
	changed()
end

-- a piece's size after registering: { height } for a strip, { minHeight } for a section, clamped like at
-- registration. Not saved: the add-on sets it each session. The window catches up on its next (coalesced) refresh
function MP.SetSize(id, size)
	if type(size) ~= "table" then
		return false
	end
	for _, piece in ipairs(ns.guidePanels or {}) do
		if piece.id == id then
			local field, lo, hi
			if piece.kind == "strip" and tonumber(size.height) then
				field, lo, hi = "height", 12, 120
			elseif piece.kind == "section" and tonumber(size.minHeight) then
				field, lo, hi = "minHeight", 24, 300
			else
				return false
			end
			local value = math.max(lo, math.min(hi, tonumber(size[field])))
			if value ~= piece[field] then
				piece[field] = value
				for _, fn in ipairs(listeners) do
					pcall(fn)
				end
				if ns.RefreshAll then
					ns.RefreshAll()
				end
			end
			return true
		end
	end
	return false
end

function MP.OnChange(fn)
	listeners[#listeners + 1] = fn
end

-- pieces stacked down an area `height` tall (nil: as short as they go). collapsed[id]: a hidden piece's bar in
-- the arranger. Returns each piece's { top, height } (top down from the area's top), each divider's top, the
-- height they need, and whether a section can take more (without one, the window fits the strips exactly)
function MP.Layout(pieces, height, collapsed)
	local first = pieces[1]
	local pad = (first and not first.legacy and Skin.Theme() == "default") and PAD or 0
	local fixed, flexMin, flexes = pad + math.max(0, #pieces - 1) * DIVIDER, 0, false
	for _, piece in ipairs(pieces) do
		if collapsed and collapsed[piece.id] then
			fixed = fixed + COLLAPSED_H
		elseif piece.kind == "strip" then
			fixed = fixed + piece.height
		else
			flexMin = flexMin + piece.minHeight
			flexes = true
		end
	end
	local needed = fixed + flexMin
	local extra = math.max(0, (height or needed) - needed)
	local spots, dividers, y = {}, {}, pad
	for i, piece in ipairs(pieces) do
		if i > 1 then
			dividers[#dividers + 1] = y + GAP
			y = y + DIVIDER
		end
		local h
		if collapsed and collapsed[piece.id] then
			h = COLLAPSED_H
		elseif piece.kind == "strip" then
			h = piece.height
		else
			h = piece.minHeight + extra * piece.minHeight / flexMin
		end
		spots[i] = { top = y, height = h }
		y = y + h
	end
	return spots, dividers, needed, flexes
end

-- a hairline between pieces, on a host frame (the skins fade textures sitting on a window itself)
function MP.Divider(host)
	local line = host:CreateTexture(nil, "ARTWORK")
	line:SetHeight(1)
	Skin.Line(line, 0.25)
	return line
end

function MP.PlaceDividers(window, host, lines, dividers)
	for i, top in ipairs(dividers) do
		local line = lines[i]
		if not line then
			line = MP.Divider(host)
			lines[i] = line
		end
		line:ClearAllPoints()
		line:SetPoint("TOPLEFT", window, "TOPLEFT", 14, -(MP.TOP + top))
		line:SetPoint("TOPRIGHT", window, "TOPRIGHT", -14, -(MP.TOP + top))
		line:Show()
	end
	for i = #dividers + 1, #lines do
		lines[i]:Hide()
	end
end

local function nameOf(piece)
	local label = piece.label or piece.id
	return label:sub(1, 1):upper() .. label:sub(2)
end
MP.NameOf = nameOf

local function addonTitle(piece)
	local addon = piece.addon
	if not addon then
		return nil
	end
	local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or _G.GetAddOnMetadata
	local ok, title = pcall(get, addon, "Title")
	return ok and type(title) == "string" and title ~= "" and title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or addon
end

-- Options --------------------------------------------------------------------------------------------------

local MOCK_MIN_W, MOCK_MAX_W, MOCK_MIN_H, MOCK_MAX_H = 290, 340, 140, 360
local CLICK_SLOP = 4 -- a press that moves less is a click
local SETTINGS_TOP = 52 -- the pane's heading and show switch

local function clamp(v, lo, hi)
	return math.max(lo, math.min(hi, v))
end

local function sampleTitle()
	local dungeon = ns.SelectedDungeon and ns.SelectedDungeon()
	return dungeon and dungeon.name or "The Deadmines"
end

local function errorHandler()
	return geterrorhandler and geterrorhandler() or print
end

-- an add-on's own sample, or its name where it has none
local function buildPreview(piece, holder)
	if type(piece.preview) == "function" then
		local ok = xpcall(function() piece.preview(holder) end, errorHandler())
		if ok then
			return
		end
	end
	local name = ns.CreateLabel(holder, nameOf(piece), "GameFontHighlight")
	name:SetPoint("CENTER", 0, piece.kind == "strip" and 0 or 7)
	name:SetAlpha(0.6)
	if piece.kind ~= "strip" then
		local note = ns.CreateLabel(holder, "No preview from this add-on yet", "GameFontDisableSmall")
		note:SetPoint("TOP", name, "BOTTOM", 0, -3)
	end
end

-- a piece's settings: its name, the show switch, then what its add-on builds into the pane (settings(pane))
local function buildSettings(piece, frame)
	local heading = ns.CreateLabel(frame, nameOf(piece), "GameFontNormal")
	heading:SetPoint("TOPLEFT", 0, 0)
	local from = addonTitle(piece)
	if from then
		local sub = ns.CreateLabel(frame, "from " .. from, "GameFontDisableSmall")
		sub:SetPoint("BOTTOMLEFT", heading, "BOTTOMRIGHT", 6, 0)
	end
	frame.show = ns.CreateOptionCheckbox(frame, -2, -22, "Show in the Mini Panel", not MP.Hidden(piece.id), function(checked)
		MP.SetHidden(piece.id, not checked)
	end, "Untick to leave " .. piece.label .. " out of the Mini Panel. It stays in this preview, so you can tick it again.")

	local function newPane()
		local pane = CreateFrame("Frame", nil, frame)
		pane:SetPoint("TOPLEFT", 0, -SETTINGS_TOP)
		pane:SetPoint("TOPRIGHT", 0, -SETTINGS_TOP)
		pane:SetHeight(1)
		return pane
	end
	local function note(pane, text)
		local label = ns.CreateLabel(pane, text, "GameFontDisableSmall")
		label:SetPoint("TOPLEFT", 4, -2)
		label:SetPoint("RIGHT", 0, 0)
		label:SetJustifyH("LEFT")
		label:SetWordWrap(true)
		pane:SetHeight(32)
	end
	local pane = newPane()
	local function fit()
		frame:SetHeight(SETTINGS_TOP + math.max(1, pane:GetHeight() or 1))
		if frame.onFit then
			frame.onFit()
		end
	end
	if type(piece.settings) == "function" then
		hooksecurefunc(pane, "SetHeight", fit)
		pane:SetScript("OnSizeChanged", fit)
		local ok = xpcall(function() piece.settings(pane) end, errorHandler())
		if not ok then
			pane:Hide()
			pane = newPane()
			note(pane, "Its settings couldn't load. /reload to try again. If it keeps happening, please tell its author.")
		end
	else
		note(pane, "There's nothing to set for " .. piece.label .. ".")
	end
	fit()
end

-- a wash on the selected piece, fainter than the hover one: the preview should still read as the panel
local function selectedWash(frame)
	local tex = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
	tex:SetAllPoints()
	if Skin.IsActive() then
		tex:SetColorTexture(1, 1, 1, 0.03)
	else
		tex:SetColorTexture(1, 0.82, 0, 0.06)
	end
	tex:Hide()
	return function(shown)
		tex:SetShown(shown)
	end
end

-- The Mini Panel as it'll look inside a dungeon, beside the selected piece's settings. Click a piece to
-- select it, drag it to move it. onResize() whenever the box's height changes (the settings pane grows)
function MP.BuildOptionsBox(parent, y, onResize)
	local pieces = MP.Pieces()
	if #pieces == 0 then
		return nil
	end
	local savedW = ns.MiniPanelSize()
	local mockW = clamp(savedW, MOCK_MIN_W, MOCK_MAX_W)
	local chrome = MP.TOP + MP.BOTTOM
	-- the panel's size, never under what every piece needs (an add-on can resize its piece)
	local fullH
	local function measure()
		local _, savedH = ns.MiniPanelSize()
		local _, _, allNeed = MP.Layout(MP.Pieces())
		fullH = math.max(clamp(savedH, MOCK_MIN_H, MOCK_MAX_H), allNeed + chrome)
	end
	measure()
	local box = ns.CreateSectionBox(parent, y, fullH + 90, "Mini Panel")

	local reset = ns.CreateButton(box, "Reset", 80, 22, function() MP.Reset() end,
		"Puts every piece back in its add-on's own order, and shows them all.")
	reset:SetPoint("TOPRIGHT", -12, -28)
	local help = ns.CreateLabel(box, "Inside a dungeon, while Guide Me has nothing to show, add-ons put their pieces here. "
		.. "This is how it'll look. Click a piece to change its settings, or drag it up or down to move it.", "GameFontHighlightSmall")
	help:SetPoint("TOPLEFT", 12, -30)
	help:SetPoint("RIGHT", reset, "LEFT", -16, 0)
	help:SetJustifyH("LEFT")
	help:SetWordWrap(true)

	-- ticked, the rest of the section folds away
	local applyOff
	local off = ns.CreateOptionCheckbox(box, 10, -30, "Disable the Mini Panel", MP.Off(), function(checked)
		MP.SetOff(checked)
		applyOff()
	end, "Add-ons like Worth Preparing: Loot stop showing their pieces in it, inside dungeons and out. "
		.. "Guide Me's own window has its own switch, in Guide above.")
	off:ClearAllPoints()
	off:SetPoint("TOPLEFT", help, "BOTTOMLEFT", -2, -8)

	local mock = CreateFrame("Frame", nil, box, "BackdropTemplate")
	mock:SetSize(mockW, fullH)
	mock:SetPoint("TOPLEFT", off, "BOTTOMLEFT", 2, -10)
	ns.ApplyWindowChrome(mock, sampleTitle())
	mock.close:EnableMouse(false)
	local minimize = ns.CreateButton(mock, "_", 20, 18, function() end)
	minimize:SetPoint("RIGHT", mock.close, "LEFT", -4, 0)
	ns.SetSign(minimize, "_")
	minimize:EnableMouse(false)
	-- the real one's Start over arrow, there once an add-on registers one
	local startOver = ns.CreateButton(mock, "", 20, 18, function() end)
	startOver:SetPoint("TOP", minimize, "TOP")
	startOver:SetPoint("LEFT", mock, "LEFT", 10, 0)
	startOver:EnableMouse(false)
	local arrow = startOver:CreateTexture(nil, "OVERLAY")
	arrow:SetTexture("Interface\\Buttons\\UI-RefreshButton")
	arrow:SetSize(12, 12)
	arrow:SetPoint("CENTER")
	arrow:SetDesaturated(Skin.Theme() ~= "default")
	ns.RegisterTourTarget("options.startOver", startOver)
	local grip = CreateFrame("Button", nil, mock)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -4, 4)
	grip:SetNormalTexture("Interface/ChatFrame/UI-ChatIM-SizeGrabber-Up")
	grip:EnableMouse(false)
	Skin.ResizeGrip(grip)
	local lineHost = CreateFrame("Frame", nil, mock)
	lineHost:SetAllPoints()
	local lines = {}
	local base = mock:GetFrameLevel()

	local host = CreateFrame("Frame", nil, box)
	host:SetPoint("TOPLEFT", mock, "TOPRIGHT", 18, -4)
	host:SetPoint("RIGHT", box, "RIGHT", -12, 0)
	host:SetHeight(1)

	local parts, settingsFrames = {}, {}
	local selected = pieces[1].id
	local pressed, pressY, dragging, grabOffset
	local layout

	local function resize()
		local frame = settingsFrames[selected]
		local paneH = frame and frame:GetHeight() or 0
		local helpH = math.max(12, math.ceil(help:GetStringHeight() or 12))
		local h = 30 + helpH + 8 + 24 + 10
		if not MP.Off() then
			h = h + math.max(fullH, paneH + 4) + 12
		end
		h = math.floor(h + 0.5)
		if math.abs((box:GetHeight() or 0) - h) >= 1 then
			box:SetHeight(h)
			if onResize then
				onResize()
			end
		end
	end

	local function selectPiece(id)
		selected = id
		local frame = settingsFrames[id]
		if not frame then
			for _, piece in ipairs(MP.Pieces()) do
				if piece.id == id then
					frame = CreateFrame("Frame", nil, host)
					frame:SetPoint("TOPLEFT", 0, 0)
					frame:SetPoint("TOPRIGHT", 0, 0)
					frame:SetHeight(1)
					settingsFrames[id] = frame
					buildSettings(piece, frame)
					frame.onFit = function()
						if selected == id then
							resize()
						end
					end
				end
			end
		end
		for other, f in pairs(settingsFrames) do
			f:SetShown(other == id)
		end
		for pid, part in pairs(parts) do
			part.mark(pid == id)
		end
		resize()
	end

	local function partFor(piece)
		local part = parts[piece.id]
		if part then
			return part
		end
		part = {}
		parts[piece.id] = part
		part.holder = CreateFrame("Frame", nil, mock)
		part.holder:SetFrameLevel(base + 2)
		part.holder:SetPoint("TOPLEFT", 10, -MP.TOP)
		part.holder:SetPoint("TOPRIGHT", -10, -MP.TOP)
		part.holder:SetHeight(math.max(1, piece.kind == "strip" and piece.height or piece.minHeight))
		buildPreview(piece, part.holder)

		local overlay = CreateFrame("Button", nil, mock)
		part.overlay = overlay
		overlay:SetFrameLevel(base + 40)
		overlay:SetAllPoints(part.holder)
		part.wash = overlay:CreateTexture(nil, "BACKGROUND")
		part.wash:SetAllPoints()
		Skin.Hover(part.wash, 0.12)
		part.wash:Hide()
		part.mark = selectedWash(overlay)
		part.mark(piece.id == selected)
		part.hiddenText = ns.CreateLabel(overlay, nameOf(piece) .. " (hidden)", "GameFontDisableSmall")
		part.hiddenText:SetPoint("LEFT", 6, 0)
		local from = addonTitle(piece)
		local tip = nameOf(piece) .. (from and (", from " .. from) or "")
			.. ".\n\nClick it to change its settings. Drag it up or down to move it."
		-- no tooltip mid-drag: it would cover the panel
		overlay:SetScript("OnEnter", function(self)
			part.wash:Show()
			if not dragging then
				ns.ShowSmallTooltip(self, tip)
			end
		end)
		overlay:SetScript("OnLeave", function()
			if dragging ~= piece then
				part.wash:Hide()
			end
			ns.HideSmallTooltip()
		end)
		overlay:SetScript("OnMouseDown", function(_, button)
			if button ~= "LeftButton" then
				return
			end
			local scale = mock:GetEffectiveScale()
			local _, cy = GetCursorPosition()
			pressY = cy / scale
			pressed = piece
			grabOffset = (mock:GetTop() - MP.TOP) - pressY - (part.top or 0)
			mock:SetScript("OnUpdate", function()
				if not dragging then
					local _, y = GetCursorPosition()
					if math.abs(y / mock:GetEffectiveScale() - pressY) < CLICK_SLOP then
						return
					end
					dragging = piece
					ns.HideSmallTooltip()
					part.holder:SetFrameLevel(base + 30)
					overlay:SetFrameLevel(base + 45)
				end
				layout()
			end)
		end)
		overlay:SetScript("OnMouseUp", function()
			if pressed ~= piece then
				return
			end
			pressed = nil
			mock:SetScript("OnUpdate", nil)
			if dragging == piece then
				dragging = nil
				part.holder:SetFrameLevel(base + 2)
				overlay:SetFrameLevel(base + 40)
				if not overlay:IsMouseOver() then
					part.wash:Hide()
				end
				local ids = {}
				for i, p in ipairs(part.order or {}) do
					ids[i] = p.id
				end
				MP.SetOrder(ids)
			end
			selectPiece(piece.id)
		end)
		return part
	end

	local function place(part, top, h)
		part.holder:ClearAllPoints()
		part.holder:SetPoint("TOPLEFT", 10, -(MP.TOP + top))
		part.holder:SetPoint("TOPRIGHT", -10, -(MP.TOP + top))
		part.holder:SetHeight(math.max(1, h))
	end

	-- while dragging, the others make room around where the dragged one would land
	layout = function()
		measure()
		local order = MP.Pieces()
		local collapsed = {}
		for _, piece in ipairs(order) do
			collapsed[piece.id] = MP.Hidden(piece.id) or nil
		end
		local _, _, need, flexes = MP.Layout(order, nil, collapsed)
		local mockH = flexes and fullH or clamp(need + chrome, 60, fullH)
		local area = mockH - chrome
		mock:SetHeight(mockH)
		local dragTop
		if dragging then
			local scale = mock:GetEffectiveScale()
			local _, cy = GetCursorPosition()
			dragTop = (mock:GetTop() - MP.TOP) - cy / scale - grabOffset
			local now = MP.Layout(order, area, collapsed)
			local center
			for i, piece in ipairs(order) do
				if piece == dragging then
					center = dragTop + now[i].height / 2
				end
			end
			local rest, at = {}, 1
			for i, piece in ipairs(order) do
				if piece ~= dragging then
					rest[#rest + 1] = piece
					if center > now[i].top + now[i].height / 2 then
						at = #rest + 1
					end
				end
			end
			table.insert(rest, at, dragging)
			order = rest
		end
		local spots, dividers = MP.Layout(order, area, collapsed)
		for i, piece in ipairs(order) do
			local part = partFor(piece)
			part.order = order
			local spot = spots[i]
			part.top = spot.top
			local hidden = collapsed[piece.id] == true
			part.holder:SetShown(not hidden)
			part.hiddenText:SetShown(hidden)
			if piece == dragging then
				place(part, clamp(dragTop, 0, math.max(0, area - spot.height)), spot.height)
			else
				place(part, spot.top, spot.height)
			end
			part.overlay:ClearAllPoints()
			part.overlay:SetAllPoints(part.holder)
		end
		MP.PlaceDividers(mock, lineHost, lines, dividers)
		mock.title:SetText(sampleTitle())
		startOver:SetShown(#(ns.startOvers or {}) > 0)
		reset:SetEnabled(MP.Customized())
		for id, frame in pairs(settingsFrames) do
			frame.show:SetChecked(not MP.Hidden(id))
		end
		resize()
	end

	MP.OnChange(function()
		if not dragging then
			layout()
		end
	end)
	box:HookScript("OnShow", function()
		if not dragging then
			layout()
			resize()
		end
	end)
	applyOff = function()
		local on = not MP.Off()
		mock:SetShown(on)
		host:SetShown(on)
		reset:SetShown(on)
		resize()
	end
	layout()
	selectPiece(selected)
	applyOff()
	return box
end
