local ns = WorthPreparing

-- WorthPreparing.API: the supported surface for add-ons that build on Worth Preparing.
-- Anything else on WorthPreparing is internal and can change in any release.
-- version bumps only on a breaking change; additions keep it.
local API = { version = 1 }
ns.API = API
ns.pluginTabs = {}

local CORE_IDS = { dungeons = true, roster = true, party = true, options = true, about = true }

-- spec: id, label, build(content) once, refresh() whenever the tab is showing and Worth Preparing refreshes,
-- addon (its folder name) and version (for /wprep debug), debug() its own lines for the report, perCharacter = true
-- when it answers for one character (the tab bar's "Viewing" picker shows on it). Register while loading: the window takes its tabs when first built.
function API.RegisterTab(spec)
	if type(spec) ~= "table" or type(spec.id) ~= "string" or type(spec.label) ~= "string" or type(spec.build) ~= "function" then
		error("WorthPreparing.API.RegisterTab: needs id, label and build", 2)
	end
	if CORE_IDS[spec.id] then
		error("WorthPreparing.API.RegisterTab: \"" .. spec.id .. "\" is taken", 2)
	end
	for _, tab in ipairs(ns.pluginTabs) do
		if tab.id == spec.id then
			error("WorthPreparing.API.RegisterTab: \"" .. spec.id .. "\" is already registered", 2)
		end
	end
	if ns.MainFrameBuilt() then
		ns.Debug.Log("api", "tab " .. spec.id .. " registered after the window was built")
		return false
	end
	ns.pluginTabs[#ns.pluginTabs + 1] = {
		id = spec.id,
		label = spec.label,
		build = spec.build,
		refresh = spec.refresh,
		addon = spec.addon,
		version = spec.version,
		debug = spec.debug,
		perCharacter = spec.perCharacter == true,
		plugin = true,
	}
	return true
end

-- spec: id, label, build(page) once, returning the height it used; addon. Shows as its own page in Options.
-- Register while loading, like tabs.
ns.pluginOptions = {}
function API.RegisterOptions(spec)
	if type(spec) ~= "table" or type(spec.id) ~= "string" or type(spec.label) ~= "string" or type(spec.build) ~= "function" then
		error("WorthPreparing.API.RegisterOptions: needs id, label and build", 2)
	end
	for _, page in ipairs(ns.pluginOptions) do
		if page.id == spec.id then
			error("WorthPreparing.API.RegisterOptions: \"" .. spec.id .. "\" is already registered", 2)
		end
	end
	if ns.MainFrameBuilt() then
		ns.Debug.Log("api", "options " .. spec.id .. " registered after the window was built")
		return false
	end
	ns.pluginOptions[#ns.pluginOptions + 1] = { id = spec.id, label = spec.label, build = spec.build, addon = spec.addon }
	return true
end

-- A piece of the Mini Panel (Guide Me's small window). Whenever Guide Me has nothing to show there (paused
-- inside a dungeon, or not running), every piece that wants it stacks in it, in the player's order, at one
-- shared size. Full docs: API.md. spec:
--   id, label (lowercase: "showing <label> instead"), addon (folder name)
--   wants() whether it has something to show now. Tie it to where you are, not to mid-fight events: the
--     layout only changes out of combat, so a piece that turns up in a fight waits for it to end
--   build(holder) once; refresh(holder) on every refresh while it shows; title() the window's title (the
--     first piece that gives one wins)
--   kind "strip": a fixed `height` (12-120). "section": shares what's left, never under `minHeight` (24-300,
--     default 60); the window grows to fit. Any other kind is a section (API.guideKinds lists what's built)
--   order: where it goes by default, low first (default 500; ties by addon, then id). The player can move or hide it
--   preview(holder) once: a sample for the arranger in Options. No secure frames in it
--   settings(pane) once, when the player first selects the piece in the arranger: build its settings into
--     pane (WP sets the width), then pane:SetHeight(h), again whenever its rows show or hide
-- Without kind: the 0.3 contract, one section that sorts out its own gap under the title.
-- Register while loading, like tabs.
API.guideKinds = { strip = true, section = true }
-- settings(pane) is supported
API.guidePanelSettings = true
-- API.SetGuidePanelSize is supported
API.guidePanelResize = true

ns.guidePanels = {}
function API.RegisterGuidePanel(spec)
	if type(spec) ~= "table" or type(spec.id) ~= "string" or type(spec.label) ~= "string"
		or type(spec.wants) ~= "function" or type(spec.build) ~= "function" then
		error("WorthPreparing.API.RegisterGuidePanel: needs id, label, wants and build", 2)
	end
	for _, panel in ipairs(ns.guidePanels) do
		if panel.id == spec.id then
			error("WorthPreparing.API.RegisterGuidePanel: \"" .. spec.id .. "\" is already registered", 2)
		end
	end
	local strip = spec.kind == "strip"
	local function clamp(v, lo, hi, default)
		return math.max(lo, math.min(hi, tonumber(v) or default))
	end
	ns.guidePanels[#ns.guidePanels + 1] = {
		id = spec.id, label = spec.label, addon = spec.addon, wants = spec.wants,
		build = spec.build, refresh = spec.refresh, title = spec.title,
		kind = strip and "strip" or "section",
		legacy = spec.kind == nil,
		order = tonumber(spec.order) or 500,
		height = strip and clamp(spec.height, 12, 120, 20) or nil,
		minHeight = (not strip) and clamp(spec.minHeight, 24, 300, 60) or nil,
		preview = type(spec.preview) == "function" and spec.preview or nil,
		settings = type(spec.settings) == "function" and spec.settings or nil,
	}
	return true
end

-- the player's switch for a piece (its first row in Options, Mini Panel)
function API.GuidePanelShown(id)
	return not (ns.MiniPanel.Off() or ns.MiniPanel.Hidden(id))
end

function API.SetGuidePanelShown(id, shown)
	ns.MiniPanel.SetHidden(id, not shown)
end

-- a piece's size after registering, any time: { height = h } for a strip (12-120), { minHeight = h } for a
-- section (24-300). false for an unknown id or the wrong field for its kind. Not saved: set it each session.
-- The panel re-lays out like a show or hide (after combat, if in one)
function API.SetGuidePanelSize(id, size)
	return ns.MiniPanel.SetSize(id, size)
end

-- redraw the Mini Panel soon (coalesced), for a piece whose content changed
function API.RefreshGuideWindow()
	ns.RefreshAll()
end

-- bring the Mini Panel back after it was closed (pieces that want it, or Guide Me)
function API.ShowGuideWindow()
	ns.ShowGuideWindow()
end

-- Start over: every add-on tracking "this run" drops it together, for a reset nobody heard. fn() is what yours
-- does; the same id again replaces it. Any time, not only while loading. The Mini Panel's button and
-- /wprep startover run them all; API.StartOver is supported
API.startOver = true
ns.startOvers = {}
function API.RegisterStartOver(id, fn)
	if type(id) ~= "string" or type(fn) ~= "function" then
		error("WorthPreparing.API.RegisterStartOver: needs id and a function", 2)
	end
	for _, entry in ipairs(ns.startOvers) do
		if entry.id == id then
			entry.fn = fn
			return true
		end
	end
	ns.startOvers[#ns.startOvers + 1] = { id = id, fn = fn }
	ns.RefreshAll()
	return true
end

-- each one in turn; one that errors shows it once and the rest still run. How many ran fine
local startOverFailed = {}
function API.StartOver()
	local ran = 0
	for _, entry in ipairs(ns.startOvers) do
		local ok = xpcall(entry.fn, function(err)
			if not startOverFailed[entry.id] then
				startOverFailed[entry.id] = true
				local handler = geterrorhandler and geterrorhandler()
				if handler then
					handler(err)
				end
			end
		end)
		if ok then
			ran = ran + 1
		end
	end
	ns.Debug.Log("api", "start over: " .. ran .. " of " .. #ns.startOvers)
	return ran
end

-- the dungeons you're standing in: one name, or each wing for an instance with several (Scarlet Monastery); {} outside
function API.CurrentDungeons()
	local names = {}
	for _, d in ipairs((ns.Journal.DungeonsForInstance())) do
		names[#names + 1] = d.name
	end
	return names
end

-- the wing you're in, only when it's known for sure (Scarlet Monastery), else nil
function API.CurrentWing()
	return (ns.Journal.SureWing())
end

-- fn(wing) each time the wing you're in becomes known or changes (entering, a room change, or found later)
function API.RegisterWingChanged(id, fn)
	if type(id) ~= "string" or type(fn) ~= "function" then
		error("WorthPreparing.API.RegisterWingChanged: needs id and a function", 2)
	end
	for _, entry in ipairs(ns.wingListeners) do
		if entry.id == id then
			entry.fn = fn
			return true
		end
	end
	ns.wingListeners[#ns.wingListeners + 1] = { id = id, fn = fn }
	return true
end

-- About and the tours, for add-ons (UI/About.lua, UI/Tour.lua) ----------------------------------------

-- spec: id (short, used in keys), label (e.g. "Loot", shown before its versions), addon (folder name),
-- entries (newest first, the shape of Worth Preparing's own ns.CHANGELOG). Their releases list in About
-- among Worth Preparing's, as their own blocks; an update opens the patch notes like Worth Preparing's does
ns.pluginChangelogs = {}
function API.RegisterChangelog(spec)
	if type(spec) ~= "table" or type(spec.id) ~= "string" or type(spec.label) ~= "string" or type(spec.entries) ~= "table" then
		error("WorthPreparing.API.RegisterChangelog: needs id, label and entries", 2)
	end
	ns.pluginChangelogs[#ns.pluginChangelogs + 1] = { id = spec.id, label = spec.label, addon = spec.addon, entries = spec.entries }
	return true
end

-- a tour of the add-on's own. id: "<add-on id>:<name>"; "<add-on id>:v<version>" is that release's "what's
-- new" tour (a button on it in About). intro = true: offered once to people who already had Worth
-- Preparing when the add-on arrived (newcomers get its steps in the basics tour instead)
ns.pluginIntros = {}
function API.RegisterTour(id, steps, intro)
	if type(id) ~= "string" or not id:find(":", 1, true) or type(steps) ~= "table" then
		error("WorthPreparing.API.RegisterTour: needs an id like \"loot:intro\" and steps", 2)
	end
	ns.TOURS[id] = steps
	if intro then
		ns.pluginIntros[id:match("^([^:]+)")] = id
	end
	return true
end

-- steps spliced into one of Worth Preparing's tours ("basics", "v0.2"...), before the step whose target
-- (or id) is `before`, else at the end. A step's onlyWith = "<add-on folder>" keeps it out when that's not loaded
ns.tourAdditions = {}
function API.AddTourSteps(tourID, steps, before)
	if type(tourID) ~= "string" or type(steps) ~= "table" then
		error("WorthPreparing.API.AddTourSteps: needs a tour id and steps", 2)
	end
	ns.tourAdditions[tourID] = ns.tourAdditions[tourID] or {}
	table.insert(ns.tourAdditions[tourID], { steps = steps, before = before })
	return true
end

-- a frame (or { first, last } pair, or a function returning either) a tour step can point at. Prefix the
-- name with the add-on's id ("loot.list")
function API.RegisterTourTarget(name, target)
	ns.RegisterTourTarget(name, target)
end

function API.ShowTab(id)
	return ns.SelectMainTab(id)
end

-- every dungeon Worth Preparing lists, in DungeonJournal's order: { name, min, max, levelText, location, icon }
local dungeonList
function API.Dungeons()
	if not dungeonList then
		local source = ns.Journal.Dungeons()
		if #source == 0 then
			return {}
		end
		dungeonList = {}
		for i, d in ipairs(source) do
			dungeonList[i] = { name = d.name, min = d.min, max = d.max, levelText = d.levelText, location = d.location, icon = d.icon }
		end
	end
	return dungeonList
end

-- the dungeon open in the Dungeons tab (shared with the Party tab and add-on tabs), or nil
function API.SelectedDungeon()
	local dungeon = ns.SelectedDungeon()
	return dungeon and dungeon.name or nil
end

function API.SelectDungeon(name)
	ns.SelectDungeon(name)
end

-- by name or short name (bfd, zf): the dungeon's name, or nil
function API.FindDungeon(query)
	local dungeon = ns.Journal.FindDungeon(query)
	return dungeon and dungeon.name or nil
end

-- Worth Preparing's own "around my level" rule
function API.IsAroundLevel(name, level)
	local dungeon = ns.Journal.Find(name)
	return dungeon ~= nil and ns.Readiness.NearLevel(dungeon, level)
end

-- Worth Preparing's verdict on a dungeon: "ready", "missing", "low", "turnin", "after", "done" or "none", and its
-- short text ("Ready", "2 missing"). For the character playing, or a saved one by key (as of its last logout);
-- nil for a dungeon it doesn't list or a key it doesn't know
function API.Verdict(name, key)
	local dungeon = ns.Journal.Find(name)
	if not dungeon then
		return nil
	end
	local snapshot
	if key ~= nil and not ns.Characters.IsCurrent(key) then
		snapshot = ns.Characters.Get(key)
		if not snapshot then
			return nil
		end
	end
	local ok, result = pcall(ns.Readiness.Evaluate, dungeon, snapshot)
	if not ok or not result then
		return nil
	end
	return result.verdict, (ns.Readiness.Describe(result))
end

-- the Blizzard art Worth Preparing shows for a dungeon: art, crop {left, right, top, bottom}, aspect
-- (width / height of the whole texture); nil when there's none or the "dungeon art" option is off
function API.DungeonArt(name)
	if not ns.GetSettings().showArt then
		return nil
	end
	return ns.Art.ForDungeon(name)
end

-- Worth Preparing's "Show messages in chat" option: add-ons check it before printing
function API.ChatAllowed()
	return ns.ChatAllowed()
end

-- Worth Preparing's "Show full character names" option (Options, Characters); false before settings load
function API.ShowFullNames()
	local ok, settings = pcall(ns.GetSettings)
	return ok and type(settings) == "table" and settings.fullNames == true
end

-- the character picked in the window's "Viewing" picker: nil while it's the one playing, otherwise a copy of
-- { key (its GUID), name, class (file name, "WARRIOR"), level, faction, updated (time of its last logout) }.
-- Goes back to nil each time the window opens
function API.ViewingCharacter()
	local snapshot = ns.ViewingCharacter()
	if not snapshot then
		return nil
	end
	return {
		key = snapshot.key, name = ns.Characters.Name(snapshot), class = snapshot.class,
		level = snapshot.level, faction = snapshot.faction, updated = snapshot.updated,
	}
end

function API.PlayerLevel()
	return ns.PlayerLevel()
end

-- a coalesced refresh of the whole window, add-on tabs included
function API.Refresh()
	ns.RefreshAll()
end

-- the same widgets and theme painters Worth Preparing uses, so an add-on tab matches every theme
API.UI = {
	Skin = ns.Skin,
	COLORS = ns.COLORS,
	ColorText = ns.ColorText,
	CreateButton = ns.CreateButton,
	CreateLabel = ns.CreateLabel,
	CreateDropdown = ns.CreateDropdown,
	CreateSearchBox = ns.CreateSearchBox,
	CreateSmallCheckbox = ns.CreateSmallCheckbox,
	SetPulsing = ns.SetPulsing,
	CreateSectionBox = ns.CreateSectionBox,
	CreateOptionCheckbox = ns.CreateOptionCheckbox,
	CreateSmallEditBox = ns.CreateSmallEditBox,
	CreateSmallSlider = ns.CreateSmallSlider,
	AttachTooltip = ns.AttachTooltip,
	AttachHookTooltip = ns.AttachHookTooltip,
	SetGentleScroll = ns.SetGentleScroll,
	ApplyPanelBackdrop = ns.ApplyPanelBackdrop,
}
