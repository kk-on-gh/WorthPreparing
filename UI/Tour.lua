local ns = WorthPreparing
local Skin = ns.Skin

-- Tour engine from Worth Remembering.
-- step = { title, text, tab? ("dungeons" | "roster" | "party" | "options" | "about", or an add-on tab's id),
--   page? (an Options page: an add-on's id), onlyWith? (an add-on that must be loaded for this step), target? (ns.RegisterTourTarget
--   name) or box? (Options section box title, scrolled to), side? ("below" | "above" | "left" |
--   "right" | "center"), also? + alsoSide? (a second target with its own arrow and glow),
--   marks? (targets that get a faint box, no arrow), hook? (a STEP_HOOKS name below),
--   when? (a function: the step shows only while it returns true) }
-- no target, or a target that isn't visible, shows the box centered on the window.
-- left/right flip to the other side when the screen edge is in the way
ns.TOURS = {
	basics = {
		{
			title = "Welcome!",
			text = "This quick tour shows you around Worth Preparing. It takes about a minute.\n\nLeave any time with the X or Escape, and start it again from the About tab.",
		},
		{
			tab = "dungeons", target = "dungeons.list", side = "right", also = "dungeons.filter", alsoSide = "right",
			title = "Every dungeon, one verdict",
			text = "Each dungeon says where you stand at a glance: Ready, how many quests you're missing, Too low, Continued (a chain carries on after the run) or Done.\n\nThe dropdown picks which dungeons to list: around your level, the ones you're ready for, ones with quests to get, ones with a class quest for you, the ones you've finished, or all of them. The search box below it finds any dungeon by name, short name (bfd, zf) or one of its quests.",
		},
		{
			tab = "dungeons", target = "dungeons.verdict", side = "below", hook = "showcase",
			title = "Are you ready?",
			text = "The dungeon you pick shows its simple verdict here in big, colored text.",
		},
		{
			tab = "dungeons", target = "dungeons.quests", side = "left",
			title = "Its quests",
			text = "Grouped by what's left to do: get before going in, turn in, picked up inside, in your log, after the run, not yet (level too low) and done.\n\nEach one says what's next, chains included. Hover for its objective and notes, click to open it in your quest log (or DungeonJournal, for one you haven't picked up), and Go puts a waypoint on it.",
		},
		{
			tab = "dungeons", target = "dungeons.guide", side = "below",
			title = "Guide Me",
			text = "Plans the whole trip: every quest you still need, each chain's later steps in order, then the dungeon's entrance. It pauses while you're inside, and after the run it takes you to the turn-ins and any chain steps that carry on outside.\n\nWith Shortest Path Forever or TomTom, it plots every stop and guides you along. The Mini Panel, a small window, shows the next stop, and Skip leaves out one you don't want.",
		},
		{
			tab = "dungeons", target = "dungeons.character", side = "right",
			title = "Your other characters",
			text = "Switch whose quests you're looking at.",
		},
		{
			tab = "roster", target = "roster.grid", side = "center",
			title = "Roster",
			text = "Every character against every dungeon, side by side: who's ready, who's missing what, who has turn-ins waiting.\n\nHover a cell for the details, click it to open that character's view of that dungeon. 'Characters' picks who shows; right-click a name to hide or forget one.",
		},
		{
			tab = "party", target = "party.share", side = "below",
			title = "Party",
			text = "Your group's dungeon quests side by side, for everyone in it who shares theirs. Tick the box to share yours (it's off until you do); it only ever goes to your group.\n\nPick a dungeon to see each quest for each person, and Share hands out what you have that they can take right now, one quest at a time as each is answered.\n\nMissing something they have? Ask sends them a small request, and one click on their end shares it all.",
		},
		{
			tab = "options", box = "Guide", side = "below",
			title = "Waypoints",
			text = "Pick what the guide uses: Shortest Path Forever, TomTom, or the game's default map pin. Automatic picks the best one you have.",
		},
		{
			tab = "options", box = "Mini Panel", side = "below", also = "options.startOver", alsoSide = "left",
			when = function() return #ns.MiniPanel.Pieces() > 0 and #(ns.startOvers or {}) > 0 end,
			title = "The Mini Panel",
			text = "Inside a dungeon, while Guide Me waits outside, your add-ons stack their pieces in the Mini Panel. "
				.. "This preview is how it'll look: drag pieces into the order you like, click one for its settings, "
				.. "or turn them all off.\n\nThe arrow at its top left starts the run over for them all, for when a dungeon "
				.. "was reset and they didn't notice.",
		},
		{
			tab = "options", box = "Mini Panel", side = "below",
			when = function() return #ns.MiniPanel.Pieces() > 0 and #(ns.startOvers or {}) == 0 end,
			title = "The Mini Panel",
			text = "Inside a dungeon, while Guide Me waits outside, your add-ons stack their pieces in the Mini Panel. "
				.. "This preview is how it'll look: drag pieces into the order you like, click one for its settings, "
				.. "or turn them all off.",
		},
		{
			tab = "options", box = "General", side = "below",
			title = "Make it yours",
			text = "Themes (Default, Dark or EllesmereUI), a font, opacity, scale and more.",
		},
		{
			tab = "about", target = "about.tours", side = "below",
			title = "About",
			text = "Patch notes, ways to reach me, and this tour again whenever you want it.",
		},
		{
			title = "That's it!",
			text = "I hope Worth Preparing helps you get ready for dungeons. Reach out if you have any feedback, etc.\n\nGood luck in there!",
		},
	},
	-- "what's new" tours, one per version, started from that version's patch notes in About.
	-- keep only the newest three, the About tab ignores older ones anyway
	["v0.5"] = {
		{
			when = function() return #ns.MiniPanel.Pieces() > 0 end,
			title = "What's new in 0.5",
			text = "A quick look at reading quests in your quest log, the Mini Panel, and starting a dungeon over.",
		},
		{
			when = function() return #ns.MiniPanel.Pieces() == 0 end,
			title = "What's new in 0.5",
			text = "A quick look at reading quests in your quest log, right from the Dungeons tab.",
		},
		{
			tab = "dungeons", target = "dungeons.quests", side = "left", hook = "showcase",
			title = "Read the whole quest",
			text = "Click a quest you have in your log and your quest log opens on it, in front of this window: "
				.. "the full description, objectives and rewards. One you haven't picked up still opens in the Dungeon Journal, "
				.. "and Shift-click always does.\n\nThanks to /u/ThoughtShes18 on Reddit for the idea!",
		},
		{
			tab = "options", box = "Mini Panel", side = "below",
			when = function() return #ns.MiniPanel.Pieces() > 0 end,
			title = "The Mini Panel",
			text = "Guide Me's small window is now called the Mini Panel. Inside a dungeon, add-ons like Worth Preparing: Loot "
				.. "stack their pieces in it.\n\nDrag them into the order you like here, click one for its settings, "
				.. "or turn them all off with Disable the Mini Panel.",
		},
		{
			tab = "options", box = "Mini Panel", side = "below", also = "options.startOver", alsoSide = "left",
			when = function() return #(ns.startOvers or {}) > 0 and not ns.MiniPanel.Off() end,
			title = "Start over",
			text = "Inside a dungeon, the arrow at the top left of the Mini Panel starts the run over for every add-on that keeps track of it. "
				.. "Use it when the dungeon was reset and they didn't notice.\n\nIt asks first, and waits out fights. "
				.. "/wprep startover does the same.",
		},
		{
			tab = "about", target = "about.addons", side = "right",
			title = "That's all for 0.5",
			text = "Add-ons for Worth Preparing lists what's made for it and whether you have each one.\n\n"
				.. "Thanks for using Worth Preparing! Questions, ideas or bugs: my contact info is at the top right.",
		},
	},
	["v0.4"] = {
		{
			title = "What's new in 0.4",
			text = "A quick look at hiding the dungeons you don't care about.",
		},
		{
			tab = "dungeons", target = "dungeons.list", side = "right", also = "dungeons.filter", alsoSide = "right",
			title = "Hide a dungeon",
			text = "Right-click any dungeon in the list and pick \"Hide this dungeon\". Each character hides its own.\n\n"
				.. "\"Hidden dungeons\" in the dropdown lists them, and right-clicking one there shows it again. "
				.. "In a group, a dungeon only leaves the Party tab when everyone has hidden it.\n\nThanks to /u/ffball on Reddit for the idea!",
		},
		{
			tab = "options", box = "Dungeon list", side = "below",
			title = "Tidy the list",
			text = "Two new options move finished dungeons, or ones with no quests for this character, to Hidden too. "
				.. "One you show again stays in the list.\n\n\"Show them all again\" brings back everything this character hid.",
		},
		{
			tab = "about",
			title = "That's all for 0.4",
			text = "Thanks for using Worth Preparing! Questions, ideas or bugs: my contact info is at the top right.",
		},
	},
	["v0.2"] = {
		{
			title = "What's new in 0.2",
			text = "A quick look at what's new: Guide Me's own window, skipping stops, and things to grab before you go in.",
		},
		{
			tab = "dungeons", target = "dungeons.guide", side = "below", hook = "showcase",
			title = "The Guide Me window",
			text = "Start Guide Me and a small window shows the next stop, where it is and how far, with an icon for what to do there, and \"Stop 4 of 5\" across the whole trip.\n\nDrag and resize it anywhere. Closed it? \"Show guide window\" under Skip stop brings it back. With Shortest Path Forever it also says how to get there.",
		},
		{
			tab = "dungeons", target = "dungeons.skip", side = "below",
			title = "Skip a stop",
			text = "While Guide Me runs, Skip (here under Stop Guide, and in the small window) leaves the next stop's quest out of this trip and moves on. Undo skip brings it back.\n\nThe dungeon still counts it as missing, so Ready stays honest.",
		},
		{
			tab = "dungeons", target = "dungeons.quests", side = "left", hook = "showcase",
			title = "Things to grab first",
			text = "Some quests need things picked up before you go in, like the crate and command stick next to the quest giver for Blueleaf Tubers. Until they're in your bags, the quest tells you what to grab, and Guide Me stops for each one.",
		},
		{
			tab = "options", box = "Guide", side = "below",
			title = "Your call",
			text = "Rather not have the small window? Turn it off here.\n\nMap buttons now zoom in on the spot and mark it, on OpenMap's map too.",
		},
		{
			tab = "about",
			title = "That's all for 0.2",
			text = "Thanks for using Worth Preparing! Questions, ideas or bugs: my contact info is at the top right.",
		},
	},
}

local STEP_HOOKS = {
	-- a dungeon with quests to show, when the one open has none
	showcase = {
		onEnter = function()
			local dungeon = ns.SelectedDungeon and ns.SelectedDungeon()
			if dungeon and #ns.Readiness.Evaluate(dungeon).rows > 0 then
				return
			end
			local level = ns.PlayerLevel()
			for _, candidate in ipairs(ns.Journal.Dungeons()) do
				if ns.Readiness.NearLevel(candidate, level) and #ns.Readiness.Evaluate(candidate).rows > 0 then
					ns.SelectDungeon(candidate.name)
					return
				end
			end
		end,
	},
}

local function runHook(step, name, ...)
	local hook = step and step.hook and STEP_HOOKS[step.hook]
	if hook and hook[name] then
		pcall(hook[name], ...)
	end
end

local targets = ns.tourTargets


local BOX_WIDTH, PAD, ARROW_GAP = 300, 14, 26
local ARROW_FILE = "Interface\\TalentFrame\\TalentFrame-Parts"
local ROTATION = { up = 180, down = 0, left = 90, right = 270 }
-- side the box sits on -> direction its arrow points
local ARROW_DIR = { below = "up", above = "down", right = "left", left = "right" }

local callout, highlight, arrow, glow, proxy, boxProxy, alsoArrow, alsoGlow, alsoHighlight, alsoProxy
local tour, stepIndex

-- size is set once at creation; the clamped helper swaps width/height itself
local function rotate(tex, degrees)
	if SetClampedTextureRotation then
		SetClampedTextureRotation(tex, degrees)
	else
		tex:SetRotation(math.rad(degrees))
	end
end

local function hideGlowPieces(frame, keys)
	for _, key in ipairs(keys) do
		if frame[key] then
			frame[key]:Hide()
		end
	end
end

local function newGlowBox(name)
	local ok, frame = pcall(CreateFrame, "Frame", name, UIParent, "GlowBoxTemplate")
	if ok then
		return frame
	end
	frame = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
	frame:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
	frame:SetBackdropColor(0.1, 0.08, 0.02, 0.95)
	frame:SetBackdropBorderColor(1, 0.82, 0, 1)
	return frame
end

local function buildCallout()
	callout = newGlowBox("WPrepTourCallout")
	callout:SetFrameStrata("FULLSCREEN_DIALOG")
	callout:SetToplevel(true)
	callout:SetClampedToScreen(true)
	callout:EnableMouse(true)
	callout:SetWidth(BOX_WIDTH)
	tinsert(UISpecialFrames, "WPrepTourCallout")
	Skin.Panel(callout, "float")
	callout.artHost = Skin.CreateArtHost(callout)

	callout.title = Skin.Text(callout, "OVERLAY", "GameFontNormalLarge")
	callout.title:SetPoint("TOPLEFT", PAD, -PAD)
	callout.title:SetPoint("RIGHT", -28, 0)
	callout.title:SetJustifyH("LEFT")
	Skin.Heading(callout.title)

	callout.body = Skin.Text(callout, "OVERLAY", "GameFontHighlight")
	callout.body:SetPoint("TOPLEFT", callout.title, "BOTTOMLEFT", 0, -8)
	callout.body:SetWidth(BOX_WIDTH - 2 * PAD)
	callout.body:SetJustifyH("LEFT")
	callout.body:SetSpacing(2)

	local close = CreateFrame("Button", nil, callout, "UIPanelCloseButton")
	close:SetSize(24, 24)
	close:SetPoint("TOPRIGHT", -2, -2)
	close:SetScript("OnClick", function()
		ns.EndTour()
		callout:Hide()
	end)
	Skin.CloseButton(close)

	callout.next = CreateFrame("Button", nil, callout, "UIPanelButtonTemplate")
	callout.next:SetSize(80, 22)
	Skin.Button(callout.next)
	callout.next:SetPoint("BOTTOMRIGHT", -PAD, PAD - 2)
	callout.next:SetScript("OnClick", function()
		if not (tour and stepIndex) then
			callout:Hide()
		elseif stepIndex < #tour then
			ns.ShowTourStep(stepIndex + 1)
		else
			ns.EndTour()
		end
	end)

	callout.back = CreateFrame("Button", nil, callout, "UIPanelButtonTemplate")
	callout.back:SetSize(80, 22)
	Skin.Button(callout.back)
	callout.back:SetPoint("RIGHT", callout.next, "LEFT", -6, 0)
	callout.back:SetText("Back")
	callout.back:SetScript("OnClick", function()
		if not (tour and stepIndex) then
			callout:Hide()
			return
		end
		ns.ShowTourStep(stepIndex - 1)
	end)

	callout.counter = Skin.Text(callout, "OVERLAY", "GameFontDisableSmall")
	callout.counter:SetPoint("LEFT", callout, "BOTTOMLEFT", PAD, PAD + 9)

	callout:SetScript("OnHide", function()
		if tour then
			ns.EndTour()
		end
	end)

	arrow = callout.artHost:CreateTexture(nil, "ARTWORK")
	arrow:SetTexture(ARROW_FILE)
	arrow:SetTexCoord(0.78515625, 0.99218750, 0.54687500, 0.58789063)
	arrow:SetSize(53, 21)
	glow = callout.artHost:CreateTexture(nil, "BORDER")
	glow:SetTexture(ARROW_FILE)
	glow:SetTexCoord(0.40625000, 0.66015625, 0.77343750, 0.82812500)
	glow:SetSize(65, 28)
	glow:SetBlendMode("ADD")
	glow:SetAlpha(0.5)
	glow:SetPoint("CENTER", arrow, "CENTER")

	highlight = newGlowBox(nil)
	highlight:SetFrameStrata("FULLSCREEN_DIALOG")
	highlight:EnableMouse(false)
	hideGlowPieces(highlight, { "BG", "ShadowTopLeft", "ShadowTopRight", "ShadowBottomLeft", "ShadowBottomRight",
		"ShadowTop", "ShadowBottom", "ShadowLeft", "ShadowRight" })
	if highlight.SetBackdropColor then
		highlight:SetBackdropColor(0, 0, 0, 0)
	end

	alsoArrow = callout.artHost:CreateTexture(nil, "ARTWORK")
	alsoArrow:SetTexture(ARROW_FILE)
	alsoArrow:SetTexCoord(0.78515625, 0.99218750, 0.54687500, 0.58789063)
	alsoArrow:SetSize(37, 15)
	alsoArrow:SetAlpha(0.8)
	alsoGlow = callout.artHost:CreateTexture(nil, "BORDER")
	alsoGlow:SetTexture(ARROW_FILE)
	alsoGlow:SetTexCoord(0.40625000, 0.66015625, 0.77343750, 0.82812500)
	alsoGlow:SetSize(46, 20)
	alsoGlow:SetBlendMode("ADD")
	alsoGlow:SetAlpha(0.2)
	alsoGlow:SetPoint("CENTER", alsoArrow, "CENTER")

	alsoHighlight = newGlowBox(nil)
	alsoHighlight:SetFrameStrata("FULLSCREEN_DIALOG")
	alsoHighlight:EnableMouse(false)
	hideGlowPieces(alsoHighlight, { "BG", "ShadowTopLeft", "ShadowTopRight", "ShadowBottomLeft", "ShadowBottomRight",
		"ShadowTop", "ShadowBottom", "ShadowLeft", "ShadowRight" })
	if alsoHighlight.SetBackdropColor then
		alsoHighlight:SetBackdropColor(0, 0, 0, 0)
	end
	-- the secondary pointer is a quieter version of the main one
	alsoHighlight:SetAlpha(0.45)

	proxy = CreateFrame("Frame", nil, UIParent)
	alsoProxy = CreateFrame("Frame", nil, UIParent)
	boxProxy = CreateFrame("Frame", nil, UIParent)
end

-- Options boxes are keyed by page and title (UI/Options.lua CreateSectionBox)
local function boxKey(step)
	return (step.page or "wp") .. ":" .. step.box
end

-- boxes the tour opened, closed again when it moves on
local expandedByTour = {}

local function expandBox(key)
	local entry = ns.tourBoxes[key]
	if entry and entry.toggle and not entry.expanded then
		entry.toggle()
		expandedByTour[key] = true
	end
end

local function collapseBox(key)
	if not expandedByTour[key] then
		return
	end
	expandedByTour[key] = nil
	local entry = ns.tourBoxes[key]
	if entry and entry.toggle and entry.expanded then
		entry.toggle()
	end
end

local function scrollFrameOf(box)
	local child = box:GetParent()
	local scroll = child and child:GetParent()
	if scroll and scroll.GetObjectType and scroll:GetObjectType() == "ScrollFrame" then
		return scroll, child
	end
end

local function scrollToBox(key)
	local entry = ns.tourBoxes[key]
	local box = entry and entry.box
	if not box then
		return
	end
	local scroll, child = scrollFrameOf(box)
	if not (scroll and child:GetTop() and box:GetTop()) then
		return
	end
	local offset = child:GetTop() - box:GetTop() - 8
	scroll:SetVerticalScroll(math.max(0, math.min(offset, scroll:GetVerticalScrollRange() or 0)))
end

-- the part of the box currently scrolled into view
local function boxTarget(key)
	local entry = ns.tourBoxes[key]
	local box = entry and entry.box
	if not (box and box:IsVisible()) then
		return nil
	end
	local scroll = scrollFrameOf(box)
	if not scroll then
		return box
	end
	local top, bottom = box:GetTop(), box:GetBottom()
	local visTop, visBottom = math.min(top, scroll:GetTop()), math.max(bottom, scroll:GetBottom())
	if visTop <= visBottom then
		return nil
	end
	boxProxy:SetParent(scroll)
	boxProxy:ClearAllPoints()
	boxProxy:SetPoint("TOPLEFT", box, "TOPLEFT", 0, visTop - top)
	boxProxy:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", 0, visBottom - top)
	boxProxy:Show()
	return boxProxy
end

-- flips left/right when the box wouldn't fit on that side of the screen
local function fitSide(side, target)
	if side ~= "left" and side ~= "right" then
		return side
	end
	local scale = target:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local need = (BOX_WIDTH + ARROW_GAP + 10) * callout:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local roomRight = UIParent:GetWidth() - target:GetRight() * scale
	local roomLeft = target:GetLeft() * scale
	if side == "right" and roomRight < need then
		return roomLeft >= need and "left" or "center"
	elseif side == "left" and roomLeft < need then
		return roomRight >= need and "right" or "center"
	end
	return side
end

local function resolveTarget(name, pairProxy)
	pairProxy = pairProxy or proxy
	local target = name and targets[name]
	if type(target) == "function" then
		target = target()
	end
	if type(target) == "table" and target[1] then
		local first, last = target[1], target[2] or target[1]
		if not (first:IsVisible() and last:IsVisible()) then
			return nil
		end
		pairProxy:ClearAllPoints()
		pairProxy:SetPoint("TOPLEFT", first, "TOPLEFT")
		pairProxy:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT")
		pairProxy:Show()
		return pairProxy
	end
	if target and target.IsVisible and target:IsVisible() then
		return target
	end
	return nil
end

-- faint boxes around specific controls a step mentions. "glow" (soft gold) or "red"
-- (plain border)
local MARK_STYLE = "glow"
local MARK_PAD = 6
local marks = {}

local function getMark(i)
	if marks[i] then
		return marks[i]
	end
	local mark
	if MARK_STYLE == "red" then
		mark = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
		mark:SetBackdrop({ edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 2 })
		mark:SetBackdropBorderColor(0.9, 0.15, 0.15, 0.9)
	else
		mark = newGlowBox(nil)
		hideGlowPieces(mark, { "BG", "ShadowTopLeft", "ShadowTopRight", "ShadowBottomLeft", "ShadowBottomRight",
			"ShadowTop", "ShadowBottom", "ShadowLeft", "ShadowRight" })
		if mark.SetBackdropColor then
			mark:SetBackdropColor(0, 0, 0, 0)
		end
		mark:SetAlpha(0.35)
	end
	mark:SetFrameStrata("FULLSCREEN_DIALOG")
	mark:EnableMouse(false)
	mark.proxy = CreateFrame("Frame", nil, UIParent)
	marks[i] = mark
	return mark
end

local function hideMarks()
	for _, mark in ipairs(marks) do
		mark:Hide()
	end
end

local function placeMarks(step)
	hideMarks()
	for i, name in ipairs(step.marks or {}) do
		local mark = getMark(i)
		local target = resolveTarget(name, mark.proxy)
		if target then
			mark:ClearAllPoints()
			mark:SetPoint("TOPLEFT", target, "TOPLEFT", -MARK_PAD, MARK_PAD)
			mark:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", MARK_PAD, -MARK_PAD)
			mark:SetFrameLevel(callout:GetFrameLevel() - 1)
			mark:Show()
		end
	end
end

-- the arrow sits on `side` of the target, pointing at it
local ALSO_ARROW_DIR = { left = "right", right = "left", above = "down", below = "up" }
-- room between the target and its box, so the glow border clears the text
local ALSO_PAD = 8

local function placeAlso(step)
	alsoArrow:Hide()
	alsoGlow:Hide()
	alsoHighlight:Hide()
	local target = step.also and resolveTarget(step.also, alsoProxy)
	if not target then
		return
	end
	alsoHighlight:ClearAllPoints()
	alsoHighlight:SetPoint("TOPLEFT", target, "TOPLEFT", -ALSO_PAD, ALSO_PAD)
	alsoHighlight:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", ALSO_PAD, -ALSO_PAD)
	alsoHighlight:SetFrameLevel(callout:GetFrameLevel() - 1)
	alsoHighlight:Show()

	local side = step.alsoSide or "left"
	local dir = ALSO_ARROW_DIR[side] or "right"
	rotate(alsoArrow, ROTATION[dir])
	rotate(alsoGlow, ROTATION[dir])
	alsoArrow:ClearAllPoints()
	local gap = ALSO_PAD + 3
	if side == "left" then
		alsoArrow:SetPoint("RIGHT", target, "LEFT", -gap, 0)
	elseif side == "right" then
		alsoArrow:SetPoint("LEFT", target, "RIGHT", gap, 0)
	elseif side == "above" then
		alsoArrow:SetPoint("BOTTOM", target, "TOP", 0, gap)
	else
		alsoArrow:SetPoint("TOP", target, "BOTTOM", 0, -gap)
	end
	alsoArrow:Show()
	alsoGlow:Show()
end

local function placeUnsafe(step)
	callout.title:SetText(step.title or "")
	callout.body:SetText(step.text or "")
	callout.counter:SetText(stepIndex .. " / " .. #tour)
	callout.back:SetEnabled(stepIndex > 1)
	callout.next:SetText(stepIndex < #tour and "Next" or "Finish")
	local height = PAD + callout.title:GetStringHeight() + 8 + callout.body:GetStringHeight() + 14 + 22 + PAD
	callout:SetHeight(height)

	local target
	if step.box then
		target = boxTarget(boxKey(step))
	else
		target = resolveTarget(step.target)
	end
	local side = target and fitSide(step.side or "center", target) or "center"
	callout:ClearAllPoints()
	arrow:Hide()
	glow:Hide()
	highlight:Hide()

	if not target then
		local main = ns.EnsureMainFrame and ns.EnsureMainFrame()
		local anchor = (main and main:IsShown()) and main or UIParent
		callout:SetPoint("CENTER", anchor, "CENTER")
	else
		highlight:ClearAllPoints()
		highlight:SetPoint("TOPLEFT", target, "TOPLEFT", -4, 4)
		highlight:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 4, -4)
		highlight:SetFrameLevel(callout:GetFrameLevel() - 1)
		highlight:Show()

		if side == "below" then
			callout:SetPoint("TOP", target, "BOTTOM", 0, -ARROW_GAP)
		elseif side == "above" then
			callout:SetPoint("BOTTOM", target, "TOP", 0, ARROW_GAP)
		elseif side == "right" then
			callout:SetPoint("LEFT", target, "RIGHT", ARROW_GAP, 0)
		elseif side == "left" then
			callout:SetPoint("RIGHT", target, "LEFT", -ARROW_GAP, 0)
		else
			callout:SetPoint("CENTER", target, "CENTER")
		end

		local dir = ARROW_DIR[side]
		if dir then
			rotate(arrow, ROTATION[dir])
			rotate(glow, ROTATION[dir])
			arrow:ClearAllPoints()
			if dir == "up" then
				arrow:SetPoint("BOTTOM", callout, "TOP", 0, 2)
			elseif dir == "down" then
				arrow:SetPoint("TOP", callout, "BOTTOM", 0, -2)
			elseif dir == "left" then
				arrow:SetPoint("RIGHT", callout, "LEFT", -2, 0)
			else
				arrow:SetPoint("LEFT", callout, "RIGHT", 2, 0)
			end
			arrow:Show()
			glow:Show()
		end
	end
	callout:Show()
	placeAlso(step)
	placeMarks(step)
	runHook(step, "onPlaced", callout)
end

-- a failed placement still leaves a usable, centered box instead of a stuck one
local function place(step)
	local ok, err = pcall(placeUnsafe, step)
	if not ok then
		ns.Print("Tour step failed to place: " .. tostring(err))
		callout:ClearAllPoints()
		callout:SetPoint("CENTER", UIParent, "CENTER")
		arrow:Hide()
		glow:Hide()
		highlight:Hide()
		alsoHighlight:Hide()
		hideMarks()
		callout:Show()
	end
end

local function leaveStep(nextStep)
	local step = tour and stepIndex and tour[stepIndex]
	if not step then
		return
	end
	runHook(step, "onLeave")
	if step.box and not (nextStep and nextStep.box and boxKey(nextStep) == boxKey(step)) then
		collapseBox(boxKey(step))
	end
end

function ns.ShowTourStep(index)
	if not tour or not tour[index] then
		return
	end
	local step = tour[index]
	leaveStep(step)
	stepIndex = index
	local tab = step.tab or (step.page and "options")
	if tab and ns.SelectMainTab then
		ns.SelectMainTab(tab)
	end
	-- Options has a page per add-on: a step without one means Worth Preparing's own
	if tab == "options" and ns.SelectOptionsSubTab then
		ns.SelectOptionsSubTab(step.page)
	end
	if step.box then
		expandBox(boxKey(step))
	end
	runHook(step, "onEnter")
	-- tab switches, box rebuilds and filter reflow settle on the next frame; a box is
	-- scrolled to first, then measured a frame later
	C_Timer.After(0, function()
		if not (tour and stepIndex == index) then
			return
		end
		if step.box then
			scrollToBox(boxKey(step))
			C_Timer.After(0, function()
				if tour and stepIndex == index then
					place(step)
				end
			end)
		else
			place(step)
		end
	end)
end

-- a tour as it runs: add-ons' steps spliced in (UI/API.lua), and steps for add-ons that aren't loaded left out
local function compose(id)
	local base = ns.TOURS[id]
	if not base then
		return nil
	end
	local steps = {}
	for _, step in ipairs(base) do
		steps[#steps + 1] = step
	end
	for _, addition in ipairs((ns.tourAdditions or {})[id] or {}) do
		local at = #steps + 1
		for i, step in ipairs(steps) do
			if addition.before and (step.target == addition.before or step.id == addition.before) then
				at = i
				break
			end
		end
		for n, step in ipairs(addition.steps) do
			table.insert(steps, at + n - 1, step)
		end
	end
	local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
	local kept = {}
	for _, step in ipairs(steps) do
		local wanted = true
		if step.when then
			local ok, yes = pcall(step.when)
			wanted = ok and yes and true or false
		end
		if wanted and (not step.onlyWith or (loaded and loaded(step.onlyWith))) then
			kept[#kept + 1] = step
		end
	end
	return kept
end

ns.TourSteps = compose

function ns.StartTour(id)
	local steps = compose(id or "basics")
	if not steps or #steps == 0 then
		return
	end
	if not callout then
		buildCallout()
	end
	if tour then
		leaveStep()
	end
	tour = steps
	ns.ShowTourStep(1)
end

function ns.EndTour()
	if not tour then
		return
	end
	leaveStep()
	tour, stepIndex = nil, nil
	if callout then
		callout:Hide()
		highlight:Hide()
		alsoHighlight:Hide()
		hideMarks()
	end
end

StaticPopupDialogs["WPREP_TOUR_OFFER"] = {
	text = "Welcome to Worth Preparing!\n\nWant a quick tour of the basics? It takes about a minute.",
	button1 = "Take the tour",
	button2 = "No thanks",
	OnAccept = function()
		ns.StartTour("basics")
	end,
	OnCancel = function(_, _, reason)
		if reason == "clicked" then
			ns.Print("No problem. You can take the tour any time from the About tab.")
		end
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

StaticPopupDialogs["WPREP_ADDON_TOUR_OFFER"] = {
	text = "%s is new here.\n\nWant a quick look at what it adds to Worth Preparing?",
	button1 = "Show me",
	button2 = "No thanks",
	OnAccept = function(_, data)
		ns.StartTour(data)
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

-- once per account, the first time the window opens; an add-on that arrives later offers its own, once
function ns.OfferTourOnce()
	if ns.WasTourOffered() then
		local intro = ns.PendingIntros and table.remove(ns.PendingIntros, 1)
		if intro then
			local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
			local title = (meta and meta(intro.addon, "Title")) or intro.addon
			C_Timer.After(0.3, function()
				StaticPopup_Show("WPREP_ADDON_TOUR_OFFER", title, nil, intro.id)
			end)
		end
		return
	end
	ns.MarkTourOffered()
	C_Timer.After(0.3, function()
		StaticPopup_Show("WPREP_TOUR_OFFER")
	end)
end
