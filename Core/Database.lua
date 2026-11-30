local ns = WorthPreparing

local function fillDefaults(target, defaults)
	for key, value in pairs(defaults) do
		if type(value) == "table" then
			if type(target[key]) ~= "table" then
				target[key] = {}
			end
			fillDefaults(target[key], value)
		elseif target[key] == nil then
			target[key] = value
		end
	end
end

function ns.InitDatabase()
	if type(WorthPreparingDB) ~= "table" then
		WorthPreparingDB = {}
	end
	fillDefaults(WorthPreparingDB, ns.Defaults)
	ns.db = WorthPreparingDB
	-- 0.2: the Guide Me window is on for everyone once, test builds' "off" included; after that it's your call
	if not ns.db.guideWindowOn then
		ns.db.guideWindowOn = true
		ns.db.settings.guideWindow = true
	end
end

function ns.GetSettings()
	return ns.db.settings
end

function ns.GetLastSeenVersion()
	return ns.db.lastSeenVersion
end

function ns.SetLastSeenVersion(version)
	ns.db.lastSeenVersion = version
end

-- the tour is offered once per account
function ns.WasTourOffered()
	return ns.db.tourOffered == true
end

function ns.MarkTourOffered()
	ns.db.tourOffered = true
end

-- add-ons that contribute to About (UI/API.lua): the version last seen of each, by its id
function ns.PluginSeenVersion(id)
	return ns.db.pluginSeen and ns.db.pluginSeen[id]
end

function ns.SetPluginSeenVersion(id, version)
	ns.db.pluginSeen = ns.db.pluginSeen or {}
	ns.db.pluginSeen[id] = version
end

-- a version's "what's new" tour button glows until it's been shown once
function ns.WasFeatureTourSeen(version)
	return ns.db.seenFeatureTours ~= nil and ns.db.seenFeatureTours[version] == true
end

function ns.MarkFeatureTourSeen(version)
	ns.db.seenFeatureTours = ns.db.seenFeatureTours or {}
	ns.db.seenFeatureTours[version] = true
end

function ns.ResetUISettings()
	local settings = ns.GetSettings()
	settings.windowPoint, settings.windowRelativePoint, settings.windowX, settings.windowY = nil, nil, nil, nil
	settings.windowWidth, settings.windowHeight = nil, nil
	settings.uiScale, settings.windowAlpha = 1.0, 1.0
	settings.guideScale, settings.guideAlpha = 1.0, 1.0
	settings.guideWindowSize, settings.guideWindowSizes = nil, nil
	settings.windowPositions.guideWindow = nil
	settings.listSplit = ns.Defaults.settings.listSplit
	settings.minimapIcon = { hide = false, angle = ns.Defaults.settings.minimapIcon.angle }
end
