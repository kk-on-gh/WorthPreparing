local ns = WorthPreparing

local HELP = {
	"/wprep: open or close the window",
	"/wprep check: where you stand for every dungeon and raid at your level (or the one you're in)",
	"/wprep check <name>: one dungeon or raid in detail, by name or short name (bfd, sfk, zf...)",
	"/wprep guide: show the Mini Panel again",
	"/wprep startover: start this dungeon over, for add-ons that keep track of runs (the Mini Panel's arrow button)",
	"/wprep options: open the options",
	"/wprep minimap: show or hide the minimap icon",
	"/wprep debug: a report to copy and send along with a bug report",
}

SLASH_WORTHPREPARING1 = "/wprep"
SLASH_WORTHPREPARING2 = "/worthpreparing"

SlashCmdList.WORTHPREPARING = function(msg)
	local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
	cmd = (cmd or ""):lower()
	if cmd == "" then
		ns.ToggleMainWindow()
	elseif cmd == "check" then
		if not ns.Journal.Available() then
			ns.Print("No dungeon data. Is ForeverDungeonJournal enabled?")
		elseif rest ~= "" then
			local dungeon = ns.Journal.FindDungeon(rest)
			if dungeon then
				ns.PrintVerdict(dungeon)
			else
				ns.Print("No dungeon or raid called \"" .. rest .. "\". Try its name or a short name like bfd, sfk or zf.")
			end
		else
			ns.PrintSummary()
		end
	elseif cmd == "guide" then
		ns.ShowGuideWindow()
	elseif cmd == "startover" then
		ns.AskStartOver()
	elseif cmd == "options" or cmd == "config" then
		ns.SelectOptionsTab()
	elseif cmd == "debug" then
		ns.ShowDebug()
	elseif cmd == "demo" then
		-- internal: pretend characters (Roster), group (Party) or raid, until /reload; again to clear
		local kind = rest:lower()
		if kind == "icons" then
			ns.ShowIconPreview()
		elseif kind == "request" then
			ns.Party.DemoRequest()
		elseif kind == "party" or kind == "raid" then
			if ns.Party.ToggleDemo(kind) then
				ns.Print("Pretend " .. kind .. " on, until you /reload. /wprep demo " .. kind .. " again clears it.")
				ns.SelectPartyTab()
			else
				ns.Print("Pretend " .. kind .. " cleared.")
			end
		elseif ns.Characters.ToggleDemo() then
			ns.Print("Added 12 pretend characters to the Roster, until you /reload. /wprep demo again clears them.")
			ns.SelectRosterTab()
		else
			ns.Print("Pretend characters cleared.")
		end
		ns.RefreshAll()
	elseif cmd == "art" then
		ns.Art.Report()
	elseif cmd == "minimap" then
		ns.SetMinimapIconShown(ns.GetSettings().minimapIcon.hide)
	else
		for _, line in ipairs(HELP) do
			ns.Print(line)
		end
	end
end
