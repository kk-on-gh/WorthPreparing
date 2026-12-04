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

function MP.Reset()
	ns.GetSettings().miniPanel = nil
	changed()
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

local function clamp(v, lo, hi)
	return math.max(lo, math.min(hi, v))
end

local function sampleTitle()
	local dungeon = ns.SelectedDungeon and ns.SelectedDungeon()
	return dungeon and dungeon.name or "The Deadmines"
end

-- an add-on's own sample, or its name where it has none
local function buildPreview(piece, holder)
	if type(piece.preview) == "function" then
		local ok = xpcall(function() piece.preview(holder) end, geterrorhandler and geterrorhandler() or print)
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

-- the Mini Panel as it'll look inside a dungeon: drag a piece to move it, untick it to hide it
function MP.BuildOptionsBox(parent, y)
	local pieces = MP.Pieces()
	if #pieces == 0 then
		return y
	end
	local savedW, savedH = ns.MiniPanelSize()
	local mockW = clamp(savedW, MOCK_MIN_W, MOCK_MAX_W)
	local chrome = MP.TOP + MP.BOTTOM
	local _, _, allNeed = MP.Layout(pieces)
	local fullH = clamp(math.max(savedH, allNeed + chrome), MOCK_MIN_H, MOCK_MAX_H)
	local height = fullH + 46
	local box = ns.CreateSectionBox(parent, y, height, "Mini Panel")

	local mock = CreateFrame("Frame", nil, box, "BackdropTemplate")
	mock:SetSize(mockW, fullH)
	mock:SetPoint("TOPLEFT", 12, -32)
	ns.ApplyWindowChrome(mock, sampleTitle())
	mock.close:EnableMouse(false)
	local minimize = ns.CreateButton(mock, "_", 20, 18, function() end)
	minimize:SetPoint("RIGHT", mock.close, "LEFT", -4, 0)
	minimize:EnableMouse(false)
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

	local help = ns.CreateLabel(box, "Inside a dungeon, while Guide Me has nothing to show, add-ons put their pieces here. "
		.. "This is how it'll look.\n\nDrag a piece up or down to move it. Untick one to hide it.", "GameFontHighlightSmall")
	help:SetPoint("TOPLEFT", mock, "TOPRIGHT", 16, -4)
	help:SetPoint("RIGHT", box, "RIGHT", -12, 0)
	help:SetJustifyH("LEFT")
	help:SetWordWrap(true)
	local reset = ns.CreateButton(box, "Reset", 80, 22, function() MP.Reset() end,
		"Puts every piece back in its add-on's own order, and shows them all.")
	reset:SetPoint("TOPLEFT", help, "BOTTOMLEFT", 0, -12)

	local parts = {}
	local dragging, grabOffset
	local layout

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
		part.hiddenText = ns.CreateLabel(overlay, nameOf(piece) .. " (hidden)", "GameFontDisableSmall")
		part.hiddenText:SetPoint("LEFT", 6, 0)
		part.check = ns.CreateSmallCheckbox(overlay, 18, not MP.Hidden(piece.id), function(checked)
			MP.SetHidden(piece.id, not checked)
		end)
		part.check:SetPoint("TOPRIGHT", 0, 1)
		ns.AttachTooltip(part.check, "Show " .. piece.label .. " in the Mini Panel.")
		local from = addonTitle(piece)
		ns.AttachTooltip(overlay, nameOf(piece) .. (from and (", from " .. from) or "") .. ".\n\nDrag it up or down to move it.")
		overlay:HookScript("OnEnter", function()
			part.wash:Show()
			if SetCursor then
				pcall(SetCursor, "UI_MOVE_CURSOR")
			end
		end)
		overlay:HookScript("OnLeave", function()
			if dragging ~= piece then
				part.wash:Hide()
			end
			if ResetCursor then
				pcall(ResetCursor)
			end
		end)
		overlay:SetScript("OnMouseDown", function(_, button)
			if button ~= "LeftButton" then
				return
			end
			local scale = mock:GetEffectiveScale()
			local _, cy = GetCursorPosition()
			grabOffset = (mock:GetTop() - MP.TOP) - cy / scale - (part.top or 0)
			dragging = piece
			part.holder:SetFrameLevel(base + 30)
			overlay:SetFrameLevel(base + 45)
			mock:SetScript("OnUpdate", function() layout() end)
		end)
		overlay:SetScript("OnMouseUp", function()
			if dragging ~= piece then
				return
			end
			mock:SetScript("OnUpdate", nil)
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
			part.check:SetChecked(not hidden)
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
		reset:SetEnabled(MP.Customized())
	end

	MP.OnChange(function()
		if not dragging then
			layout()
		end
	end)
	box:HookScript("OnShow", function()
		if not dragging then
			layout()
		end
	end)
	layout()
	return y - height - 6
end
