local ns = WorthPreparing
local Skin = ns.Skin

-- /wprep debug: the report in a read-only box, ready to select and copy
local frame, edit, scroll

local function fill()
	local text = ns.Debug.Report()
	edit.report = text
	edit:SetText(text)
	edit:SetCursorPosition(0)
	scroll:SetVerticalScroll(0)
end

local function build()
	frame = ns.CreatePopupFrame("WPrepDebugFrame", 760, 540, "Worth Preparing: debug report", "debug")

	local hint = ns.CreateLabel(frame, "Click Select all, press Ctrl+C, then paste it wherever you're reporting the problem.", "GameFontHighlightSmall")
	hint:SetPoint("TOPLEFT", 20, -48)
	hint:SetPoint("RIGHT", -20, 0)

	local box = CreateFrame("Frame", nil, frame, "BackdropTemplate")
	box:SetPoint("TOPLEFT", 16, -70)
	box:SetPoint("BOTTOMRIGHT", -16, 48)
	ns.ApplyPanelBackdrop(box, 0.9)

	scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 8, -8)
	scroll:SetPoint("BOTTOMRIGHT", -28, 8)
	ns.SetGentleScroll(scroll)
	Skin.ScrollBar(scroll)

	edit = CreateFrame("EditBox", nil, scroll)
	edit:SetMultiLine(true)
	edit:SetAutoFocus(false)
	edit:SetMaxLetters(0)
	Skin.SetFont(edit, "GameFontHighlightSmall")
	edit:SetWidth(680)
	scroll:SetScrollChild(edit)
	scroll:SetScript("OnSizeChanged", function(_, width) edit:SetWidth(width) end)
	-- read-only: typing puts the report back
	edit:SetScript("OnTextChanged", function(self, userInput)
		if userInput and self.report then
			self:SetText(self.report)
		end
	end)
	edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	edit:SetScript("OnCursorChanged", function(self, _, y, _, height)
		local top, bottom = scroll:GetVerticalScroll(), scroll:GetVerticalScroll() + scroll:GetHeight()
		y = -y
		if y < top then
			scroll:SetVerticalScroll(y)
		elseif y + height > bottom then
			scroll:SetVerticalScroll(math.max(0, y + height - scroll:GetHeight()))
		end
	end)

	local selectAll = ns.CreateButton(frame, "Select all", 110, 22, function()
		edit:SetFocus()
		edit:HighlightText()
	end, "Selects the whole report, ready for Ctrl+C.")
	selectAll:SetPoint("BOTTOMRIGHT", -16, 16)

	local refresh = ns.CreateButton(frame, "Refresh", 90, 22, fill, "Builds the report again with what's true right now.")
	refresh:SetPoint("RIGHT", selectAll, "LEFT", -8, 0)

	frame:SetScript("OnShow", fill)
end

function ns.ShowDebug()
	if not frame then
		build()
	end
	if frame:IsShown() then
		fill()
	else
		frame:Show()
	end
end
