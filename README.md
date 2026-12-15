# Worth Preparing

Ready or not? Find out before you zone in.

<span><span><iframe src="https://www.youtube.com/embed/XgJSonEQ6BY" width="840" height="471" allowfullscreen="allowfullscreen"></iframe></span></span>

**Worth Preparing** looks at every dungeon and raid quest you could be carrying and gives you one plain answer for each one: **you're ready to go in**, or **you're missing something, and here's exactly what and where.**

I don't know if I'm just a potato or what, but I've tried a handful of addons that offer ways to check whether or not you have all the quests before heading into dungeons and none of them are simple enough. Especially once chains start getting involved, I get confused. Am I at the right step to head in? Where do I pick up that quest? Many addons do a fantastic job of cataloguing and showing which quests pertain to a particular dungeon, and some even show a "flow chart" style. Guess even that's not simple enough. I needed a very simple "ready or not" verdict, and help finding what I need if not.

So that's what this is. You don't need to know how any of the quests or chains work, which step is the right one to be on, etc. Worth Preparing checks all of that for you and boils it down per dungeon. When the answer is "not yet", it tells you what to do next, and if you want, it walks you through it.

_**<span style="color:#e67e23"><a href="https://www.curseforge.com/wow/addons/dungeonjournal" target="_blank" rel="nofollow">Dungeon Journal</a> is absolutely required.</span>**_

**_See the optional [Worth Preparing: Loot](https://www.curseforge.com/wow/addons/worth-preparing-loot) for checking what loot drops in dungeons and is rewarded by their quests, and for tracking the loot you want._**

## Installation

Drop the `WorthPreparing` folder into your `Interface/AddOns` directory, or install it with CurseForge or any CurseForge-compatible addon manager. You'll need DungeonJournal installed too (see "What you need" below).

See [CHANGELOG.md](CHANGELOG.md) for release notes.

Making an add-on that builds on Worth Preparing? See [API.md](API.md).

## License

GPL-3.0. See [LICENSE](LICENSE).

## The short version

Open it up and every dungeon and raid gets one of these:

* **Ready:** you have every quest for it. Go in.

* **2 missing:** there's stuff to grab first. It lists each one and where to get it.

* **Turn in 3:** you finished the run, now go hand things in.

* **Too low:** its quests (or one of them) open up at a higher level. Come back later.

* **Continued:** the dungeon part's done, but a quest chain carries on outside. It shows you the next step.

* **Done:** you've done every quest there. Nice.

* **No quests:** nothing here for your character.

That's it. Everything below is just ways to get from "not ready" to "ready" with as little thinking as possible.

## What it does

**The Dungeons & Raids tab**

![image](https://cdn.jsdelivr.net/gh/kk-on-gh/WorthPreparing-Media@master/Gifs/dungeons-search.gif)

* Every dungeon with its answer next to it, filtered to the ones around your level by default.

* Raids too: Barrow Deeps, Hyjal Summit and Onyxia's Lair, listed after the dungeons with their size. Onyxia's Lair checks your Drakefire Amulet attunement, and Guide Me can take you through the whole chain.

* Other filters: only the ones you're ready for, only the ones with quests to get, only the ones with class quests, the ones you've finished, or all of them.

* A search box that takes dungeon and raid names, quest names, or the short names we're all used to (bfd, sfk, rol…).

* Click one to see its quests sorted by what needs doing: the ones you're missing up top, the stuff already in your log below, chains that carry on after the run under their own heading, and anything you've finished at the bottom.

* Every missing quest says, in simple language, what to do about it: who gives it, which item starts it, and what drops that item, or which step of a chain you're on and what the next one is.

* Quests that are part of a chain are tagged, and hovering one shows you the whole chain and where you are in it.

* Class quests are tagged too, and you can choose whether they count toward your answer.

* Quests that aren't for you (another class, the other faction, already locked out) are tucked away, with the reason why, if you're curious.

* Each dungeon gets a banner, using Blizzard's loading screen art.

_Chain quest tooltip:_ ![image](https://cdn.jsdelivr.net/gh/kk-on-gh/WorthPreparing-Media@master/Gifs/chain-hover.gif)

**Guide Me**

![image](https://cdn.jsdelivr.net/gh/kk-on-gh/WorthPreparing-Media@master/Gifs/guide-me.gif)

* One button that plans your whole trip: every quest to pick up, every chain step, every objective, in an order that makes sense, with the dungeon entrance as the last stop.

* It points you to each stop and moves on to the next one by itself as you go.

* Uses Shortest Path Forever if you have it for proper turn-by-turn routes, TomTom if you have that, or the game's own map pin if you have neither.

* It pauses while you're inside the dungeon or raid, then picks back up afterwards to walk you through your turn-ins and any chain steps that carry on outside.

* It remembers where you were if you /reload or log out.

* A small window keeps the next stop in view while you go: what to do there (with an icon for each), your progress on it ("Altered Snapjaw Shell: 3/8"), where it is, how far, and "Stop 4 of 5". Hover the stop for the whole quest. With Shortest Path Forever, it also tells you how to get there.

* It stops for anything you have to grab before going in, like the crate and command stick for Blueleaf Tubers.

* Don't want a stop? Skip it for this trip.

* It tells you clearly when the next stop is the dungeon itself, so you don't ride there on autopilot when you're done preparing.

**The Roster tab**

![image](https://cdn.jsdelivr.net/gh/kk-on-gh/WorthPreparing-Media@master/Gifs/roster-click.gif)

* Every one of your characters next to every dungeon and raid, so you can see at a glance which alt is ready for what.

* Click any cell to open it as that character.

* Each character is remembered when you log in on them.

* Hide characters you don't care about, or forget them entirely.

**The Party tab**

![image](https://cdn.jsdelivr.net/gh/kk-on-gh/WorthPreparing-Media@master/Gifs/party-share.gif)

* See where your whole group stands, quest by quest, if they run Worth Preparing too.

* Sharing is off until you turn it on, and it only goes to the group you're in. Nothing is posted in any chat channel.

* A Share button hands out every quest in your log that someone in the group needs, one at a time.

* Missing something a groupmate has? Ask them: they get a small popup once they're out of combat and out of the dungeon, and one click shares it all.

* Hover anyone's cell to see exactly what's left for them, and what comes next in a chain.

* In a raid, it shows your subgroup by default, or the whole raid if you'd rather.

**Everything else**

* `/wprep check` prints in chat where you stand for the dungeons and raids around your level. Add a name or short name (`/wprep check bfd`) for one in detail.

* An optional reminder when you zone into a dungeon or raid you're missing quests for. Only you see it.

* Three looks to choose from: Default, Dark, and EllesmereUI (if you use it), plus font, opacity, and scale settings.

* A minimap button and a guided tour, offered the first time you open it and any time from the About tab.

* `/wprep debug` builds a report you can copy and paste into a bug report, so I can figure out what went wrong (it contains character names).

![image](https://cdn.jsdelivr.net/gh/kk-on-gh/WorthPreparing-Media@master/Screenshots/options.png)

## What you need

* **Required:** DungeonJournal by Exehn. Worth Preparing reads its quest data while you play, so make sure it's installed and up to date.

* **Optional:** Shortest Path Forever or TomTom for better directions, and EllesmereUI for the matching theme.

## A few words

Worth Preparing is brand new, so there will be rough edges. If a quest shows up wrong, a direction points somewhere silly, or you've got an idea, please tell me. Bug reports, suggestions, and pull requests are all welcome.

Huge thanks to Exehn: all of the quest knowledge here comes from DungeonJournal, and none of this would work without it. The idea here was heavily inspired by Dungeon Quest Prep.

AI assistance helped me build this. I know a lot of people are tired of AI-made addons, and I get it. Every part of this one was designed, played with, and reworked by me, a person who needed it badly, until it was simple enough that even I couldn't mess it up. Hope it helps you too.
