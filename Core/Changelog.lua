local ns = WorthPreparing

-- mirrors CHANGELOG.md, newest first. the game can't read that file
ns.CHANGELOG = {
	{
		version = "0.1", date = "2026-11-26", shipped = true,
		intro = {
			"The first version. Pick a dungeon and get one clear answer: are you ready to go in?",
		},
		sections = {
			{ heading = "Added", items = {
				"A verdict for every dungeon: Ready, how many quests you're missing, Too low, or Done. The list can show dungeons around your level, the ones you're ready for, ones with quests to get, or all of them.",
				"Each dungeon's quests, grouped: get before going in, turn in, picked up inside, in your log, level too low and done. Each one says what to do next, chains included, and a click opens it in DungeonJournal.",
				"Guide Me plans the whole trip: every quest you still need, each chain's later steps in order, then the dungeon's entrance. After the run it guides you to the turn-ins. With Shortest Path Forever it orders the stops by real travel time and its tracker shows every stop; TomTom and the game's map pin work too.",
				"Search on the Dungeons tab: any dungeon by name, short name (bfd, zf) or one of its quests.",
				"For a chain step you have to finish first, Guide Me stops at each place its work happens (\"Heart of Flame (1/4)\", then \"Golem Oil\"), ticks each off as you finish it, and only then sends you to hand it in.",
				"Go on any quest for a single waypoint.",
				"Chains are marked: \"step 2 of 4 before going in\" for the ones with steps to do first, \"continues after the run\" for the ones that carry on afterwards. Hover a quest to see every step, what's done and when each happens.",
				"/wprep check lists every dungeon at your level and what each still needs; /wprep check bfd (any name or short name) shows one in detail. The minimap button's tooltip lists them too.",
				"A reminder in your own chat window (only you see it) if you enter a dungeon missing quests.",
				"The Roster tab: every character you've logged in on against every dungeon, at a glance. Hover a cell for what's missing, click it to open that character's view.",
				"The Party tab: your group's dungeon quests side by side, for everyone who shares theirs (off until you turn it on, and only ever sent to your group). Pick a dungeon to see each quest for each person; Share hands out the quests you have that someone can take right now, one at a time: the next goes out once everyone who needs it has answered. Changes show up for the others within about a second. Works in raids too, by subgroup or the whole raid.",
				"Class quests count for their class and are tagged with it (\"Paladin quest\"), on the quest and on the dungeon in the list; the \"Has class quests\" filter lists the dungeons with one left for you. Options > Characters > Count class quests leaves them out entirely.",
				"\"Show quests not for this character\" under each dungeon's quests: the ones another faction, class, profession or race gets, each with the reason. They never count toward the verdict.",
				"Show full character names (Options > Characters): first name and surname. Characters who share a first name always show both.",
				"/wprep debug: a report of what Worth Preparing sees (quests, your quest log, party messages, the guide), ready to copy into a bug report.",
				"A Character picker on the Dungeons tab, to look at any of your characters' quests. The header says who's ready elsewhere too (\"Also ready: ...\").",
				"Each dungeon's loading screen as a banner behind its name.",
				"Themes: Default, Dark and EllesmereUI, plus any font your other addons share.",
				"A guided tour, offered the first time you open it and any time from the About tab. About also has these patch notes and how to get in touch.",
			}},
		},
	},
}
