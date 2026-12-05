local ADDON_NAME = ...

WorthPreparing = WorthPreparing or {}
local ns = WorthPreparing
ns.name = ADDON_NAME

-- png/tga need the extension, only blp auto-resolves
ns.ICON = "Interface\\AddOns\\WorthPreparing\\Media\\MinimapIcon.png"
ns.PORTRAIT = "Interface\\AddOns\\WorthPreparing\\Media\\PortraitIcon.png"

ns.Defaults = {
	settings = {
		windowAlpha = 1.0,
		uiScale = 1.0,
		guideAlpha = 1.0,
		guideScale = 1.0,
		theme = "default",
		font = "",
		minimapIcon = { hide = false, angle = 210 },
		listFilter = "level",
		hideFinished = false,
		hideNoQuests = false,
		showDone = true,
		announceOnEnter = true,
		guideWindow = true,
		miniPanelOff = false,
		waypoints = "auto",
		showArt = true,
		chatMessages = true,
		showPatchNotesOnUpdate = true,
		rosterHidden = {},
		rosterAllDungeons = false,
		fullNames = false,
		countClassQuests = true,
		showUnavailable = false,
		shareParty = false,
		partyAllDungeons = false,
		partyWholeRaid = false,
		listSplit = 0.36,
		windowPositions = {},
	},
}

-- status colors carry meaning, so they stay the same under every theme
ns.COLORS = {
	ready = { 0.35, 0.9, 0.45 },
	missing = { 1, 0.55, 0.15 },
	locked = { 0.6, 0.6, 0.6 },
	done = { 0.55, 0.55, 0.55 },
	inside = { 0.35, 0.8, 1 },
	bad = { 1, 0.35, 0.3 },
}

function ns.GetAddonVersion()
	local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	return get and get(ns.name, "Version") or "?"
end

-- false when the "Show messages in chat" option is off; it covers add-ons built on Worth Preparing too
function ns.ChatAllowed()
	local settings = ns.db and ns.db.settings
	return not (settings and settings.chatMessages == false)
end

function ns.Print(msg)
	if not ns.ChatAllowed() then
		return
	end
	DEFAULT_CHAT_FRAME:AddMessage("|cffd9a54aWorth Preparing|r: " .. tostring(msg))
end

function ns.ToHex(r, g, b)
	return string.format("ff%02x%02x%02x", (r or 1) * 255, (g or 1) * 255, (b or 1) * 255)
end

function ns.ColorText(text, color)
	return "|c" .. ns.ToHex(color[1], color[2], color[3]) .. text .. "|r"
end

-- FDJ's text uses em dashes; shown here as commas
function ns.Clean(text)
	if type(text) ~= "string" then
		return text
	end
	return (text:gsub("%s*\226\128\148%s*", ", "))
end

function ns.RelativeTime(ts)
	if not ts then
		return "never"
	end
	local seconds = math.max(0, time() - ts)
	local function unit(n, word)
		return n .. " " .. word .. (n == 1 and "" or "s") .. " ago"
	end
	if seconds < 60 then
		return "just now"
	elseif seconds < 3600 then
		return unit(math.floor(seconds / 60), "minute")
	elseif seconds < 86400 then
		return unit(math.floor(seconds / 3600), "hour")
	end
	return unit(math.floor(seconds / 86400), "day")
end

function ns.PlayerLevel()
	local ok, level = pcall(UnitLevel, "player")
	return (ok and tonumber(level)) or 1
end

function ns.ApplyPanelBackdrop(frame, alpha)
	if ns.Skin.Panel(frame, (alpha or 0.7) > 0.8 and "field" or "section") then
		return
	end
	frame:SetBackdrop({
		bgFile = "Interface/Tooltips/UI-Tooltip-Background",
		edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
		edgeSize = 10,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	frame:SetBackdropColor(0.16, 0.11, 0.05, alpha or 0.7)
	frame:SetBackdropBorderColor(1, 0.82, 0, 0.4)
end
