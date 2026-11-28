local ns = WorthPreparing

-- /wprep demo icons (internal): each guide stop type's icon and some alternatives, to pick from
local MEDIA = "Interface\\AddOns\\WorthPreparing\\Media\\Icons\\"
-- "atlas:Name" is one of the game's map markers; anything else a file
local CHOICES = {
	{ label = "Pick up", current = MEDIA .. "Pickup.png", others = { "atlas:QuestNormal", "Interface\\GossipFrame\\AvailableQuestIcon" } },
	{ label = "Turn in", current = MEDIA .. "Turnin.png", others = { "atlas:QuestTurnin", "Interface\\GossipFrame\\ActiveQuestIcon" } },
	{ label = "Collect", current = MEDIA .. "Bag.png", others = { "Interface\\Icons\\INV_Misc_Bag_08" } },
	{ label = "Kill", current = MEDIA .. "Sword.png", others = { "atlas:VignetteKill" } },
	{ label = "Go / do", current = MEDIA .. "Pin.png", others = { "Interface\\Icons\\INV_Misc_Map_01" } },
	{ label = "Entrance", current = MEDIA .. "Portal.png", others = { "atlas:Dungeon" } },
}

local SIZE, GAP, ROW = 28, 70, 50
local ACTUAL = 18 -- what the Guide Me window draws them at
local LEFT = 160
local frame

local function short(path)
	if path:find("^atlas:") then
		return path:sub(7) .. " (game map marker)"
	end
	return (path:match("([^\\]+)$") or path):gsub("%.png$", "")
end

local function build()
	frame = ns.CreatePopupFrame("WPrepIconPreview", LEFT + 30 + 4 * GAP, 70 + #CHOICES * ROW, "Guide stop icons", "iconPreview")
	-- on child frames: the skins fade textures sitting on the window itself
	local body = CreateFrame("Frame", nil, frame)
	body:SetPoint("TOPLEFT", 16, -48)
	body:SetPoint("BOTTOMRIGHT", -16, 12)
	local real = ns.CreateLabel(body, "In the window", "GameFontDisableSmall")
	real:SetPoint("TOPLEFT", 76, 4)
	local heading = ns.CreateLabel(body, "Now", "GameFontDisableSmall")
	heading:SetPoint("TOPLEFT", LEFT, 4)
	local others = ns.CreateLabel(body, "Alternatives (hover for the file name)", "GameFontDisableSmall")
	others:SetPoint("TOPLEFT", LEFT + GAP, 4)
	for i, choice in ipairs(CHOICES) do
		local y = -(i - 1) * ROW - 12
		local name = ns.CreateLabel(body, choice.label, "GameFontHighlight")
		name:SetPoint("TOPLEFT", 0, y - 6)
		-- the current one at the size the Guide Me window shows it
		local small = CreateFrame("Frame", nil, body)
		small:SetSize(ACTUAL, ACTUAL)
		small:SetPoint("TOPLEFT", 96, y - 5)
		local smallTex = small:CreateTexture(nil, "ARTWORK")
		smallTex:SetAllPoints()
		smallTex:SetTexture(choice.current)
		local all = { choice.current }
		for _, path in ipairs(choice.others) do
			all[#all + 1] = path
		end
		for j, path in ipairs(all) do
			local cell = CreateFrame("Frame", nil, body)
			cell:SetSize(SIZE, SIZE)
			cell:SetPoint("TOPLEFT", LEFT + (j - 1) * GAP, y)
			local tex = cell:CreateTexture(nil, "ARTWORK")
			tex:SetAllPoints()
			if path:find("^atlas:") then
				tex:SetAtlas(path:sub(7))
			else
				tex:SetTexture(path)
			end
			local tag = ns.CreateLabel(body, j == 1 and "now" or (choice.label:sub(1, 1) .. (j - 1)), "GameFontDisableSmall")
			tag:SetPoint("TOP", cell, "BOTTOM", 0, -2)
			cell:EnableMouse(true)
			ns.AttachTooltip(cell, short(path))
		end
	end
end

function ns.ShowIconPreview()
	if not frame then
		build()
	end
	frame:Show()
end
