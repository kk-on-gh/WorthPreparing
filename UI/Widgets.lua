local ns = WorthPreparing
local Skin = ns.Skin

-- frames the tour points at, filled in as each panel builds (UI/Tour.lua)
ns.tourTargets = {}
-- Options section boxes by title: { box }
ns.tourBoxes = {}

-- target: a frame, { topLeftFrame, bottomRightFrame }, or a function returning either
function ns.RegisterTourTarget(name, target)
	ns.tourTargets[name] = target
end

-- options may be a function, rebuilt each time the menu opens
-- an option with .font shows in that font; scrollHeight caps a long menu
function ns.CreateDropdown(parent, options, isSelected, onChange, width, height, scrollHeight)
	local function getOptions()
		return type(options) == "function" and options() or options
	end
	local ok, dropdown = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")

	if ok and dropdown and dropdown.SetupMenu then
		dropdown:SetupMenu(function(_, rootDescription)
			for _, option in ipairs(getOptions()) do
				local radio = rootDescription:CreateRadio(option.text, function() return isSelected(option.value) end, function()
					dropdown:SetText(option.text)
					onChange(option.value, option.text)
				end)
				if option.font then
					Skin.PreviewMenuFont(radio, option.font)
				end
			end
			if scrollHeight then
				rootDescription:SetScrollMode(scrollHeight)
			end
		end)
	else
		dropdown = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
		dropdown:SetScript("OnClick", function(self)
			local opts = getOptions()
			local currentIndex = 1
			for i, option in ipairs(opts) do
				if isSelected(option.value) then
					currentIndex = i
					break
				end
			end
			local option = opts[(currentIndex % #opts) + 1]
			self:SetText(option.text)
			onChange(option.value, option.text)
		end)
	end

	function dropdown:Refresh()
		for _, option in ipairs(getOptions()) do
			if isSelected(option.value) then
				self:SetText(option.text)
				return
			end
		end
	end
	dropdown:Refresh()

	dropdown:SetSize(width or 150, height or 22)
	Skin.Dropdown(dropdown)

	return dropdown
end

local SMALL_BACKDROP = {
	bgFile = "Interface/Buttons/WHITE8X8",
	edgeFile = "Interface/Buttons/WHITE8X8",
	edgeSize = 1,
}

local BORDER_PIECES = {
	"TopEdge", "BottomEdge", "LeftEdge", "RightEdge",
	"TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
}

local function applySmallBackdrop(frame)
	if Skin.EditBox(frame) then
		return
	end
	frame:SetBackdrop(SMALL_BACKDROP)
	frame:SetBackdropColor(0.08, 0.06, 0.03, 0.9)
	frame:SetBackdropBorderColor(1, 0.82, 0, 0.5)
	for _, pieceName in ipairs(BORDER_PIECES) do
		local piece = frame[pieceName]
		if piece and piece.SetSnapToPixelGrid then
			piece:SetSnapToPixelGrid(false)
			piece:SetTexelSnappingBias(0)
		end
	end
end

local smallTooltip
local SMALL_TOOLTIP_MAX_WIDTH = 260

local function getSmallTooltip()
	if not smallTooltip then
		smallTooltip = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
		smallTooltip:SetFrameStrata("TOOLTIP")
		if not Skin.Panel(smallTooltip, "float") then
			smallTooltip:SetBackdrop(SMALL_BACKDROP)
			smallTooltip:SetBackdropColor(0.04, 0.03, 0.02, 1)
			smallTooltip:SetBackdropBorderColor(1, 0.82, 0, 0.6)
		end
		smallTooltip.text = Skin.Text(smallTooltip, "ARTWORK", "GameFontHighlightSmall")
		smallTooltip.text:SetPoint("TOPLEFT", 6, -5)
		smallTooltip.text:SetJustifyH("LEFT")
		smallTooltip.text:SetJustifyV("TOP")
	end
	return smallTooltip
end

-- text may be a function, resolved on every hover
local function showSmallTooltip(owner, text)
	local tip = getSmallTooltip()
	tip.owner, tip.source = owner, text
	if type(text) == "function" then
		text = text()
	end
	tip.text:SetWidth(0)
	tip.text:SetText(text)
	local width = math.min(SMALL_TOOLTIP_MAX_WIDTH, tip.text:GetStringWidth())
	tip.text:SetWidth(width)
	tip:SetWidth(width + 12)
	tip:SetHeight(tip.text:GetStringHeight() + 10)
	tip:ClearAllPoints()
	tip:SetPoint("BOTTOM", owner, "TOP", 0, 4)
	tip:Show()
end

local function hideSmallTooltip()
	if smallTooltip then
		smallTooltip:Hide()
	end
end

ns.ShowSmallTooltip = showSmallTooltip
ns.HideSmallTooltip = hideSmallTooltip

-- redraws an open tooltip, for text that changed while hovered
function ns.RefreshTooltipFor(owner)
	if smallTooltip and smallTooltip:IsShown() and smallTooltip.owner == owner then
		showSmallTooltip(owner, smallTooltip.source)
	end
end

function ns.AttachTooltip(frame, text)
	frame:SetScript("OnEnter", function(self) showSmallTooltip(self, text) end)
	frame:SetScript("OnLeave", hideSmallTooltip)
end

function ns.AttachHookTooltip(frame, text)
	frame:HookScript("OnEnter", function(self) showSmallTooltip(self, text) end)
	frame:HookScript("OnLeave", hideSmallTooltip)
end

function ns.CreateSmallCheckbox(parent, size, checked, onClick)
	size = size or 16
	local btn = CreateFrame("CheckButton", nil, parent)
	btn:SetSize(size, size)
	btn:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
	btn:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
	btn:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
	btn:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
	btn:SetDisabledCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check-Disabled")
	btn:SetChecked(checked)
	btn:SetScript("OnClick", function(self)
		onClick(self:GetChecked() and true or false)
	end)
	Skin.Checkbox(btn)

	return btn
end

function ns.CreateSmallEditBox(parent, width, height, numeric)
	local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
	box:SetSize(width, height or 16)
	applySmallBackdrop(box)
	box:SetAutoFocus(false)
	Skin.SetFont(box, GameFontHighlightSmall)
	box:SetJustifyH("CENTER")
	box:SetTextInsets(2, 2, 0, 0)
	if numeric then
		box:SetNumeric(true)
	end

	local setScript = box.SetScript
	function box:SetScript(scriptName, handler)
		if scriptName == "OnEditFocusLost" then
			local callerHandler = handler
			handler = function(self, ...)
				self:HighlightText(0, 0)
				if callerHandler then
					return callerHandler(self, ...)
				end
			end
		end
		return setScript(self, scriptName, handler)
	end
	box:SetScript("OnEditFocusLost", nil)

	local lastClickAt = 0
	box:HookScript("OnMouseUp", function(self)
		local now = GetTime()
		if now - lastClickAt < 0.35 then
			self:HighlightText()
			lastClickAt = 0
		else
			lastClickAt = now
		end
	end)

	return box
end

function ns.CreateSmallSlider(parent, width, min, max, step, getValue, setValue)
	local slider = CreateFrame("Slider", nil, parent)
	slider:SetOrientation("HORIZONTAL")
	slider:SetSize(width, 12)
	slider:SetMinMaxValues(min, max)
	slider:SetValueStep(step)
	slider:SetObeyStepOnDrag(true)
	slider:EnableMouse(true)

	local track = slider:CreateTexture(nil, "BACKGROUND")
	track:SetPoint("LEFT", 0, 0)
	track:SetPoint("RIGHT", 0, 0)
	track:SetHeight(2)
	local thumb = slider:CreateTexture(nil, "OVERLAY")
	thumb:SetSize(8, 12)
	if not Skin.Slider(slider, track, thumb) then
		track:SetColorTexture(1, 0.82, 0, 0.35)
		thumb:SetColorTexture(1, 0.82, 0, 1)
	end
	slider:SetThumbTexture(thumb)

	slider:SetValue(getValue())
	slider:SetScript("OnValueChanged", function(self, value)
		setValue(value)
	end)

	return slider
end

function ns.SavePopupPosition(frame, key)
	ns.GetSettings().windowPositions[key] = { x = frame:GetLeft(), y = frame:GetTop() }
end

function ns.RestorePopupPosition(frame, key, point, relativePoint, x, y)
	local saved = ns.GetSettings().windowPositions[key]
	frame:ClearAllPoints()
	if saved and saved.x and saved.y then
		frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.x, saved.y)
	else
		frame:SetPoint(point or "CENTER", UIParent, relativePoint or point or "CENTER", x or 0, y or 0)
	end
end

-- moves from the first pixel; OnDragStart waits for the game's drag threshold
function ns.MakeMovable(frame, onStop)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	local function stop(self)
		if not self.wpMoving then
			return
		end
		self.wpMoving = nil
		self:StopMovingOrSizing()
		if onStop then
			onStop(self)
		end
	end
	frame:SetScript("OnMouseDown", function(self, button)
		-- a frame holding secure buttons can't move mid-fight
		if button == "LeftButton" and not (InCombatLockdown() and self:IsProtected()) then
			self.wpMoving = true
			self:StartMoving()
		end
	end)
	frame:SetScript("OnMouseUp", stop)
	frame:HookScript("OnHide", stop)
end

function ns.MakePopupDraggable(frame, key)
	if frame.SetDontSavePosition then
		frame:SetDontSavePosition(true)
	end
	ns.MakeMovable(frame, function(self)
		ns.SavePopupPosition(self, key)
	end)
end

local MIN_SCROLL_STEP = 20

function ns.SetGentleScroll(scroll)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local bar = self.ScrollBar
		if not bar then
			return
		end
		local step = math.max(MIN_SCROLL_STEP, self:GetHeight() / 4)
		bar:SetValue(bar:GetValue() - delta * step)
	end)
end

-- point offsets are in the frame's own scale, so re-anchor to hold the on-screen top-left
function ns.SetScaleKeepingTopLeft(frame, scale)
	local oldScale = frame:GetEffectiveScale()
	local left, top = frame:GetLeft(), frame:GetTop()
	frame:SetScale(scale)
	if left and top then
		local ratio = oldScale / frame:GetEffectiveScale()
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * ratio, top * ratio)
		return true
	end
	return false
end

-- skinAs: the Skin painter to use, when the button isn't a plain one
function ns.CreateButton(parent, text, width, height, onClick, tooltip, skinAs)
	local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	btn:SetSize(width or 80, height or 22)
	btn:SetText(text)
	if onClick then
		btn:SetScript("OnClick", onClick)
	end
	if tooltip then
		ns.AttachHookTooltip(btn, tooltip)
	end
	Skin[skinAs or "Button"](btn)
	return btn
end

-- Worth Remembering's pager: "< Prev", "Page x / y", "Next >" along the bottom of a list.
-- Hidden on a single page; relayout(shown) runs when that flips, to give or take back the room.
ns.PAGE_BAR_HEIGHT = 26

function ns.CreatePageBar(parent, onPrev, onNext, tooltip, relayout)
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetHeight(ns.PAGE_BAR_HEIGHT)
	bar.prev = ns.CreateButton(bar, "< Prev", 70, 20, onPrev, tooltip)
	bar.prev:SetPoint("LEFT", 2, 0)
	bar.next = ns.CreateButton(bar, "Next >", 70, 20, onNext, tooltip)
	bar.next:SetPoint("RIGHT", -2, 0)
	bar.label = Skin.Text(bar, "ARTWORK", "GameFontHighlightSmall")
	bar.label:SetPoint("CENTER")
	bar:Hide()
	function bar:Set(page, pages)
		local shown = pages > 1
		self.label:SetText(("Page %d / %d"):format(page, pages))
		self.prev:SetEnabled(page > 1)
		self.next:SetEnabled(page < pages)
		if shown ~= self:IsShown() then
			self:SetShown(shown)
			if relayout then
				relayout(shown)
			end
		end
	end
	return bar
end

-- a stretchable search field with a placeholder and an x to clear; onChange(text) on every edit
function ns.CreateSearchBox(parent, placeholderText, onChange)
	local search = ns.CreateSmallEditBox(parent, 100, 20)
	search:SetJustifyH("LEFT")
	search:SetTextInsets(8, 24, 0, 0)
	local placeholder = ns.CreateLabel(search, placeholderText, "GameFontDisableSmall")
	placeholder:SetPoint("LEFT", 8, 0)
	placeholder:SetPoint("RIGHT", -24, 0)
	placeholder:SetWordWrap(false)
	local clear = CreateFrame("Button", nil, search)
	clear:SetSize(14, 14)
	clear:SetPoint("RIGHT", -5, 0)
	clear:SetNormalTexture("Interface\\FriendsFrame\\ClearBroadcastIcon")
	clear:GetNormalTexture():SetAlpha(0.6)
	clear:SetScript("OnEnter", function(self) self:GetNormalTexture():SetAlpha(1) end)
	clear:SetScript("OnLeave", function(self) self:GetNormalTexture():SetAlpha(0.6) end)
	clear:SetScript("OnClick", function()
		search:SetText("")
		search:ClearFocus()
	end)
	clear:Hide()
	search:SetScript("OnTextChanged", function(self)
		local text = self:GetText() or ""
		placeholder:SetShown(text == "")
		clear:SetShown(text ~= "")
		onChange(text)
	end)
	search:SetScript("OnEscapePressed", function(self)
		self:SetText("")
		self:ClearFocus()
	end)
	search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	search.placeholder, search.clear = placeholder, clear
	return search
end

-- Worth Saying's Rehearse pulse: themes pulse an accent glow, the stock look the button's own alpha
function ns.SetPulsing(btn, on)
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
		btn:SetAlpha(1)
	end
end

-- a dropdown of checkboxes: fill(root, onChange) adds them, summary() is what it says when closed
function ns.CreateMultiDropdown(parent, fill, summary, width, height)
	local ok, dropdown = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
	local function refresh()
		dropdown:SetText(summary())
	end
	if ok and dropdown and dropdown.SetupMenu then
		if dropdown.SetSelectionText then
			dropdown:SetSelectionText(function() return summary() end)
		end
		dropdown:SetupMenu(function(_, root) fill(root, refresh) end)
	else
		dropdown = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
		dropdown:SetScript("OnClick", function(self)
			Skin.ContextMenu(self, function(_, root) fill(root, refresh) end)
		end)
	end
	dropdown.Refresh = refresh
	dropdown:SetSize(width or 150, height or 22)
	Skin.Dropdown(dropdown)
	refresh()
	return dropdown
end

-- a drawn +, -, _ or x under the themes, the plain character in the stock look
function ns.SetSign(btn, sign)
	if not Skin.Sign(btn, sign) then
		btn:SetText(sign)
	end
end

function ns.CreateLabel(parent, text, template)
	local fs = Skin.Text(parent, "ARTWORK", template or "GameFontNormalSmall")
	fs:SetText(text or "")
	fs:SetJustifyH("LEFT")
	return fs
end

-- a popup's look (skin or dialog border, fill, close button, title) on any BackdropTemplate frame
function ns.ApplyWindowChrome(popup, title)
	local skinned = Skin.Window(popup)
	if not skinned then
		popup:SetBackdrop({
			edgeFile = "Interface/DialogFrame/UI-DialogBox-Border",
			edgeSize = 24,
			insets = { left = 8, right = 8, top = 8, bottom = 8 },
		})
		popup:SetBackdropBorderColor(0.85, 0.68, 0.3, 1)
		local fill = popup:CreateTexture(nil, "BACKGROUND", nil, -8)
		fill:SetPoint("TOPLEFT", 8, -8)
		fill:SetPoint("BOTTOMRIGHT", -8, 8)
		fill:SetColorTexture(0.1, 0.08, 0.06, 1)
	end

	local close = CreateFrame("Button", nil, popup, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)
	close:SetScript("OnClick", function() popup:Hide() end)
	Skin.CloseButton(close, popup)
	popup.close = close

	popup.title = Skin.Text(popup, "ARTWORK", "GameFontNormalLarge")
	popup.title:SetPoint("TOP", 0, -18)
	popup.title:SetText(title)
	Skin.Title(popup.title, popup)
	return skinned
end

function ns.CreatePopupFrame(globalName, width, height, title, positionKey)
	local popup = CreateFrame("Frame", globalName, UIParent, "BackdropTemplate")
	tinsert(UISpecialFrames, globalName)
	popup:SetSize(width, height)
	popup:SetFrameStrata("DIALOG")
	popup:SetToplevel(true)
	popup:SetClampedToScreen(true)
	ns.ApplyWindowChrome(popup, title)
	if positionKey then
		ns.MakePopupDraggable(popup, positionKey)
		ns.RestorePopupPosition(popup, positionKey)
	else
		popup:SetPoint("CENTER")
		ns.MakeMovable(popup)
	end
	popup:Hide()
	return popup
end
