local ns = WorthPreparing

-- mirrors CHANGELOG.md, newest first. the game can't read that file
ns.CHANGELOG = {
	{
		version = "0.6", date = "2026-12-14", shipped = true,
		sections = {
			{ heading = "Added", items = {
				"Raids: Barrow Deeps, Hyjal Summit and Onyxia's Lair, under their own heading after the dungeons, with their size.",
				"Onyxia's Lair needs the Drakefire Amulet: its attunement quest counts once it's turned in, and Guide Me takes you through the chain.",
				"Guide Me pauses inside raids too, and add-ons made for Worth Preparing, like Loot, see which raid you're in.",
				"The Mini Panel shows your progress at a stop as your quest log words it (\"Altered Snapjaw Shell: 3/8\"), one line per part left. Counts that used to be in the stop's name moved there.",
				"Hover a stop in the Mini Panel for the quest's objective, each part with your progress, who it's handed in to, and any note on the spot.",
			}},
			{ heading = "Changed", items = {
				"The Dungeons tab is now Dungeons & Raids. Its dropdown's \"Finished dungeons\" and \"Hidden dungeons\" are now \"Finished\" and \"Hidden\".",
			}},
		},
	},
	{
		version = "0.5.4", date = "2026-12-12", shipped = true,
		sections = {
			{ heading = "Fixed", items = {
				"A dungeon you've done your part of no longer says Ready just because a quest spread over several dungeons is still in your log: a cleared Scarlet Monastery wing with Into The Scarlet Monastery or In the Name of the Light, or The Test of Righteousness and Materials of Significance for Paladins. The quest's row says what's done there and where the rest is (for the character you're playing).",
				"After the run rows for a quest you're partway through say what's still to do, as your quest log words it (\"0/1 Vorrel's Wedding Ring, then turn in to Monika Sengutz\"), instead of the quest's summary, which could read as if you already had the item.",
			}},
		},
	},
	{
		version = "0.5.3", date = "2026-12-12", shipped = true,
		sections = {
			{ heading = "Fixed", items = {
				"Add-ons made for Worth Preparing, like Loot and Runs, are told as soon as it works out which Scarlet Monastery wing you're in, so going through a door it hadn't seen before no longer leaves them on the last wing.",
			}},
		},
	},
	{
		version = "0.5.2", date = "2026-12-12", shipped = true,
		sections = {
			{ heading = "Added", items = {
				"Add-ons made for Worth Preparing, like Worth Preparing: Loot, can tell which Scarlet Monastery wing you're in.",
			}},
			{ heading = "Fixed", items = {
				"In Scarlet Monastery, the Dungeons tab opens the wing you're in once it's known (from the room you're in, what you're fighting or the door you came through), instead of the Graveyard or the last wing you looked at.",
			}},
		},
	},
	{
		version = "0.5.1", date = "2026-12-06", shipped = true,
		sections = {
			{ heading = "Added", items = {
				"\"Characters to show\" in Options, Characters: pick which of your characters show on the Roster, in the Viewing picker and in \"Also ready\". It's the same list the Roster's Characters button sets.",
				"Add-ons made for Worth Preparing, like Worth Preparing: Loot, can follow the character you're viewing.",
			}},
			{ heading = "Changed", items = {
				"Picking which character to view moved from the Dungeons tab to the right end of the tab bar, and every tab that's about one character follows it. While you view someone else, it pulses and \"Viewing\" turns red, and an x brings you back to the character you're playing.",
				"Minor UI adjustments",
			}},
			{ heading = "Fixed", items = {
				"Quests that need things in your bags (Blueleaf Tubers' crate and command stick, and a few in Uldaman and Maraudon) counted as ready for your other characters and your group whatever they carried. They're now checked against their bags too. An alt you haven't played since updating, or a group member on an older Worth Preparing, says what to check instead.",
				"A quest that starts from an item dropped inside (An Unholy Alliance's Small Scroll in Razorfen Kraul) sent you back in for it while the item was already in your bags. It now says to open it, under After the run.",
			}},
		},
	},
	{
		version = "0.5", date = "2026-12-05", shipped = true,
		sections = {
			{ heading = "Highlights", items = {
				"Click a quest in your log to read it in full in your quest log.",
				"The Mini Panel: add-ons like Worth Preparing: Loot stack their pieces in it inside dungeons, arranged your way in Options, with a Start over button for runs.",
				"After the run follows more quest chains to their end.",
			}},
			{ heading = "Added", items = {
				"Add-ons like Worth Preparing: Loot now share the Mini Panel inside dungeons, stacked, instead of taking turns.",
				"A Mini Panel section in Options (only with an add-on that uses it): a preview of the panel where you drag pieces into the order you like, and click one to change its settings or hide it. \"Disable the Mini Panel\" at its top turns every add-on's pieces off at once; Guide Me's window keeps its own switch in Guide.",
				"Start over: a small arrow at the top left of the Mini Panel, for when a dungeon was reset and your add-ons didn't notice. Every add-on that keeps track of the run, like Worth Preparing: Loot, begins a new one. It shows inside a dungeon when such an add-on is installed, asks first, and waits out fights. /wprep startover does the same.",
				"About lists the add-ons made for Worth Preparing, like Worth Preparing: Loot: whether you have each one, and where to get it if not.",
				"Add-ons made for Worth Preparing, like Worth Preparing: Runs, can follow your \"Show full character names\" option (Options, Characters).",
			}},
			{ heading = "Changed", items = {
				"Guide Me's small window is now called the Mini Panel.",
				"The Mini Panel keeps one size inside dungeons, whatever add-ons show in it.",
				"Clicking a quest you have in your log opens it in your quest log, with its full description, objectives and rewards, suggested by Reddit user /u/ThoughtShes18. One you haven't picked up still opens in the Dungeon Journal, and Shift-click always does. In a fight, your quest log opens once it's over.",
				"The world map, and the quest log beside it, now opens in front of Worth Preparing's window instead of behind it, whether from a quest, a Map button or M. While both are open, whichever you click comes to the front.",
				"About's patch notes show one add-on at a time: pick Worth Preparing or an add-on like Worth Preparing: Loot next to the heading, and a glow marks one with something new to you. Each version's tour has its button in a row above the notes instead of inside them.",
			}},
			{ heading = "Fixed", items = {
				"If Guide Me took the Mini Panel back during a fight, an add-on's panel could stay on top of its next stop afterwards.",
				"A few quest chains carry on after the dungeon's quest is handed in, and Worth Preparing stopped a step short: Shaw Needs To Know (Alcaz Prison), To Ironforge or To the Undercity for Yagyin's Digest (Uldaman), and Passing the Blame, then Agamaggan's Blood (Maraudon). They now show under After the run, and Guide Me takes you to them.",
				"After the run, Guide Me kept sending you back to the entrance for a quest picked up inside whose rest happens outside, like The Glowing Shard in Wailing Caverns (speak with Sputtervalve in Ratchet). It now shows under After the run, and Guide Me takes you there. Quests with nothing to tick off, just something to deliver, also count as ready to turn in now.",
			}},
		},
	},
	{
		version = "0.4", date = "2026-12-01", shipped = true,
		sections = {
			{ heading = "Added", items = {
				"Hide dungeons you don't care about, suggested by Reddit user /u/ffball: right-click one in the Dungeons list and pick \"Hide this dungeon\". Each character hides its own. Hidden dungeons stay out of the lists and /wprep check. \"Hidden dungeons\" in the list's dropdown shows them, and Options, Dungeon list brings them all back. A dungeon only leaves the Roster when every character there hid it, and only leaves the Party tab when everyone in the group who shares hid it.",
				"\"Hide finished dungeons\" and \"Hide dungeons with no quests\" options for the Dungeons list (Options, Dungeon list). They move those dungeons to \"Hidden dungeons\", and one you show again from there stays in the list.",
				"A heart icon in Options where something came from a community suggestion: hover or click it to see who suggested what.",
			}},
			{ heading = "Fixed", items = {
				"Guide Me pauses in any dungeon you go into, not just the one it's guiding you to, so Worth Preparing: Loot keeps the window there instead of it showing directions elsewhere.",
			}},
		},
	},
	{
		version = "0.3.1", date = "2026-11-30", shipped = true,
		sections = {
			{ heading = "Added", items = {
				"Scale and opacity sliders for the Guide Me window (Options, Guide). Add-ons that use the window, like Worth Preparing: Loot, follow them too.",
			}},
			{ heading = "Changed", items = {
				"Reset UI also resets the Guide Me window's position, size, scale and opacity.",
			}},
		},
	},
	{
		version = "0.3", date = "2026-11-29", shipped = true,
		sections = {
			{ heading = "Added", items = {
				"A \"Show messages in chat\" option (Options, General) that quiets every line Worth Preparing puts in chat.",
				"The Guide Me window has a _ button, like the main window's, that folds it down to its title bar. + brings it back.",
				"Other add-ons can now add a tab, an options page, their own patch notes and tour steps, and use the Guide Me window inside dungeons, like the upcoming Worth Preparing: Loot.",
			}},
			{ heading = "Changed", items = {
				"Options: the Window section is now called General, and its switches sit in two rows under the sliders.",
			}},
			{ heading = "Fixed", items = {
				"Opening one of Worth Preparing's menus could stop the game's own player menus from working in combat (\"tried to call the protected function\" when setting a role). Worth Preparing no longer restyles menus, so they keep the game's look; EllesmereUI still skins them.",
				"Guide Me stopped with \"no known location\" on quests nothing marks on the map, like Nogg's Ring Redo (bring a ring, a bar and a gem to Nogg). It now heads for whoever takes the quest in, for when it's done, and so does Go.",
				"Windows start moving as soon as you drag them, instead of after a short delay.",
			}},
		},
	},
	{
		version = "0.2.1", date = "2026-11-28", shipped = true,
		sections = {
			{ heading = "Changed", items = {
				"The Dungeons and Party tabs share the dungeon you pick: choose one on either and the other opens on it too.",
				"A chain step in your quest log says where to find it there when the game files it under another zone (\"in your quest log under Hillsbrad Foothills\").",
			}},
			{ heading = "Fixed", items = {
				"Guide Me gave up on chain steps the journal has no map spot for, like \"Find a way into Dalaran\" in Blood in the Streets (\"the quests left have no known location\"). It now uses the game's own map marker for the quest, and so does Go.",
				"The marker a Map button puts on the world map stayed there after you closed the map.",
			}},
		},
	},
	{
		version = "0.2", date = "2026-11-27", shipped = true,
		sections = {
			{ heading = "Highlights", items = {
				"Guide Me has its own small window: the next stop, how far, and what to do there, up the whole way.",
				"Skip a stop you don't want this trip.",
				"Things you have to grab before going in (Blueleaf Tubers' crate and command stick) now count, and Guide Me stops for them.",
			}},
			{ heading = "Added", items = {
				"A small Guide Me window that stays up while you're guided: the next stop, where it is, how far, \"Stop 4 of 5\", and Map, Open, Skip and Stop buttons. Drag and resize it anywhere. Closed it? \"Show guide window\" on the dungeon's page brings it back.",
				"An icon for each stop: ! to pick up, ? to turn in, a bag to collect, a sword to kill, a pin to go somewhere, a portal for the entrance.",
				"With Shortest Path Forever, the window also says how to get there (\"Now: Take the flight path to Orgrimmar\").",
				"Skip: leave the next stop's quest out of a Guide Me trip and move on. Undo skip brings it back. The dungeon still counts it as missing.",
			}},
			{ heading = "Changed", items = {
				"Guide Me counts the whole trip (\"Stop 4 of 5\") instead of only the stops left, and says clearly when the next stop is the entrance itself, in case you're not running it right away.",
				"Map buttons zoom in on the spot and mark it, on OpenMap's stitched map too.",
			}},
			{ heading = "Fixed", items = {
				"Quests that need things grabbed before going in (Blueleaf Tubers' Crate with Holes, Command Stick and Owner's Manual, and a few in Uldaman) counted as ready as soon as you had the quest, and Guide Me moved on without them. The quest now says what to pick up until it's in your bags, and Guide Me stops for each one.",
				"A Guide Me that had finished came back after every reload.",
			}},
		},
	},
	{
		version = "0.1.1", date = "2026-11-26", shipped = true,
		sections = {
			{ heading = "Added", items = {
				"Ask for quests: on the Party tab, \"Ask <name>\" asks whoever in your group has the most quests you're missing to share them. They get a small popup once they're out of combat and out of the dungeon; one click shares them all. Needs this version on both sides.",
				"After the run: quest chains that carry on outside the dungeon get their own heading, with the next step, where it is and a Go button, and Guide Me walks you through them. A dungeon with only that left says \"Continued\".",
				"\"Finished dungeons\" in the Dungeons tab's dropdown.",
				"Guide Me carries on after a /reload or logging out, until you stop it or it's done.",
			}},
			{ heading = "Changed", items = {
				"\"Ready\" now means every quest. Holding everything but a quest you're too low for says \"1 too low\", and the header names the level.",
				"Party tab: a chain step someone has shows \"Step in log\" or \"Turn in step\" instead of \"Chain\"; hover it to see what it opens next. Hover a Share button to see what it shares and with whom.",
				"Party tab: quests that aren't for someone say \"Not yours\" or \"Not theirs\", with the reason on hover.",
				"A Dungeons tab filter or search that matches nothing now says so and closes the open dungeon, instead of leaving it there looking like a match.",
			}},
			{ heading = "Fixed", items = {
				"Someone who already shared their quests could stay missing from the Party tab after joining your group.",
				"The coloured dot in front of a dungeon's verdict was missing with the EllesmereUI theme.",
			}},
		},
	},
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
