local ns = WorthPreparing

-- A group member asking you to share quests (Core/Party.lua holds it until you're free)
local MAX_LISTED = 5
local frame

local function build()
	frame = ns.CreatePopupFrame("WPrepShareRequest", 340, 170, "Share request", "shareRequest")
	ns.RestorePopupPosition(frame, "shareRequest", "TOP", "TOP", 0, -140)

	frame.text = ns.CreateLabel(frame, "", "GameFontHighlight")
	frame.text:SetPoint("TOPLEFT", 22, -48)
	frame.text:SetPoint("RIGHT", -22, 0)
	frame.text:SetWordWrap(true)

	frame.list = ns.CreateLabel(frame, "", "GameFontHighlightSmall")
	frame.list:SetPoint("TOPLEFT", frame.text, "BOTTOMLEFT", 8, -8)
	frame.list:SetPoint("RIGHT", -22, 0)
	frame.list:SetWordWrap(true)
	frame.list:SetSpacing(2)

	local share = ns.CreateButton(frame, "Share", 120, 22, function() ns.Party.AcceptRequest() end,
		"Shares these with them, one at a time.")
	share:SetPoint("BOTTOMRIGHT", frame, "BOTTOM", -4, 18)
	local later = ns.CreateButton(frame, "Not now", 120, 22, function() ns.Party.DeclineRequest("said not now") end)
	later:SetPoint("BOTTOMLEFT", frame, "BOTTOM", 4, 18)

	-- the X or Escape counts as "not now"
	frame:SetScript("OnHide", function()
		if not frame.closing then
			ns.Party.DeclineRequest("said not now")
		end
		frame.closing = false
	end)
end

function ns.ShowShareRequest(req)
	if not frame then
		build()
	end
	local count = #req.items
	frame.text:SetText(req.who .. " is missing " .. (count == 1 and "this quest" or ("these " .. count .. " quests"))
		.. (req.dungeon and (" for " .. req.dungeon) or "") .. " and asked if you'd share:")
	local lines = {}
	for i, item in ipairs(req.items) do
		if i > MAX_LISTED then
			lines[#lines + 1] = "and " .. (count - MAX_LISTED) .. " more"
			break
		end
		lines[#lines + 1] = "- " .. ns.Clean(item.name)
	end
	frame.list:SetText(table.concat(lines, "\n"))
	frame:SetHeight(math.max(150, 48 + frame.text:GetStringHeight() + 8 + frame.list:GetStringHeight() + 56))
	frame.closing = false
	frame:Show()
end

function ns.HideShareRequest()
	if frame and frame:IsShown() then
		frame.closing = true
		frame:Hide()
	end
end
