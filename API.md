# Worth Preparing add-on API

Add-ons can build on Worth Preparing through `WorthPreparing.API`. Anything else on the `WorthPreparing` table is internal and can change in any release.

- Declare `## Dependencies: WorthPreparing` in your TOC, and name your add-on as an addition ("Worth Preparing: Something").
- `API.version` changes only on a breaking change. New functions and fields are added without bumping it, so check for what you need (`if API.guideKinds and API.guideKinds.strip then`) instead of comparing versions.
- Register everything while your add-on loads. Worth Preparing builds its window the first time it's opened, and anything registered after that is ignored (the call returns `false`).
- Your callbacks run in protected calls. If one errors, the error shows once and that part of your add-on is left out, so the rest of Worth Preparing keeps working.

## The Mini Panel

The Mini Panel is Worth Preparing's small window. While Guide Me runs, it shows the next stop. When Guide Me has nothing to show there (paused inside a dungeon, or not running), add-ons can show pieces of their own in it.

Every piece that wants the panel at that moment stacks in it, top to bottom, with a thin line between pieces. The player decides which pieces show and in what order (Options, Mini Panel), so your `order` is only a default. The panel has one size, shared by all pieces, that the player drags to whatever they like.

```lua
local API = WorthPreparing.API

API.RegisterGuidePanel({
	id = "runs.timer",           -- unique; prefix it with your add-on
	label = "run times",         -- lowercase, reads in "showing run times instead"
	addon = "WorthPreparing_Runs", -- your folder name
	kind = "strip",              -- "strip" or "section"
	height = 18,                 -- strips: fixed height, 12 to 120
	order = 300,                 -- default place, low first (default 500)
	wants = function() return MyAddon.InsideDungeon() end,
	build = function(holder) end,   -- once, the first time it shows
	refresh = function(holder) end, -- every time the panel refreshes while it shows
	title = function() return MyAddon.DungeonName() end, -- optional
	preview = function(holder) end, -- optional, for the arranger in Options
	settings = function(pane) end, -- optional, the piece's settings in the arranger
})
```

### Fields

| Field | Required | What it does |
|---|---|---|
| `id` | yes | Unique name. Prefix it with your add-on's (`"loot.list"`). It keys the player's saved order and hiding, so don't change it between releases. |
| `label` | yes | Lowercase name for the piece. The panel says "Guide Me is paused in here, showing *label* instead", and Options shows it capitalized. |
| `wants()` | yes | Whether the piece has something to show right now. |
| `build(holder)` | yes | Builds the piece's frames into `holder`, once. Anchor to `holder`'s edges: its height changes with the layout. |
| `addon` | no | Your add-on's folder name, for Options and `/wprep debug`. |
| `kind` | no | `"strip"`: a fixed height. `"section"`: shares the space left after the strips. Any other value is treated as `"section"`, so an older Worth Preparing still shows a piece from a newer add-on. `API.guideKinds` lists the kinds this version builds. |
| `height` | strips | A strip's height, 12 to 120 (default 20). |
| `minHeight` | no | The least a section needs, 24 to 300 (default 60). Sections share what's left in proportion to their `minHeight`. If they don't fit, the panel grows. Both sizes can change later (see below). |
| `order` | no | Default place in the stack, low first (default 500). Ties go by `addon`, then `id`. Leave gaps (300, 500, 700) so other add-ons can fit between. |
| `refresh(holder)` | no | Updates the piece, on every refresh while it shows. Call `API.RefreshGuideWindow()` when your data changes. |
| `title()` | no | The panel's title. The first piece in the stack that returns one wins. Otherwise it's the first piece's label. |
| `preview(holder)` | no | Draws a sample of the piece into `holder`, once, for the preview the player arranges pieces on in Options. Make it look like the real thing with made-up content. **No secure frames**: the preview sits inside Options. Without one, Options shows the piece's name. |
| `settings(pane)` | no | Builds the piece's settings into `pane`, once, the first time the player selects the piece in the arranger. See below. Check `API.guidePanelSettings` before relying on it. |

### Rules that keep the panel usable in combat

A piece can hold secure buttons (targeting a boss, for example), and the game won't let a window that contains them move, resize or show and hide parts in combat. So:

- **Tie `wants()` to where the player is, not to what happens in a fight.** A run timer should want the panel from the moment you zone in and show "Not started", not appear on the first pull. Layout changes made in combat wait until it ends.
- Changing your piece's text and textures in `refresh` is always fine. Only the stacking waits.

### Each piece stands alone

The player can hide any piece or move it anywhere, so a piece never relies on another being there or next to it. If your loot list only makes sense under your boss row, give the list its own short header ("Loot from Mutanus") too.

### Changing your piece's size

```lua
if API.guidePanelResize then
	API.SetGuidePanelSize("loot.list", { minHeight = 140 }) -- a section
	API.SetGuidePanelSize("runs.timer", { height = 24 })    -- a strip
end
```

- A strip takes `height` (12 to 120), a section `minHeight` (24 to 300), clamped like at registration. It returns `false` for an unknown id, or the wrong field for the piece's kind.
- Call it any time: while loading (from your saved settings), with the panel up, or from your settings pane. Worth Preparing doesn't save it, so set it again each session.
- The panel re-lays out as it does when a piece is shown or hidden: it grows if the pieces now need more, sections share what's left again, and in combat it waits until the fight ends. The arranger's preview follows straight away; redraw your preview from your holder's `OnSizeChanged` if it depends on the size.

### Settings for your piece

In Options, the Mini Panel section shows the panel's preview with a settings pane beside it. Clicking a piece selects it (it gets an outline), and the pane shows its settings: the piece's name, a "Show in the Mini Panel" switch, then whatever your `settings(pane)` builds.

- Worth Preparing sets the pane's width. Anchor your widgets to its left and right edges and build them with `API.UI` (`CreateOptionCheckbox`, `CreateDropdown`, `CreateSmallSlider`...), so they match every theme.
- Call `pane:SetHeight(h)` when you're done, and again whenever your own rows show or hide. The Options page grows or shrinks to fit.
- When a setting changes how the piece looks, redraw your preview too, so the player sees the change straight away.
- If `settings` errors, the pane says its settings couldn't load. Without `settings`, it says there's nothing to set.

Keep the piece's settings here, not on your own Options page as well: one place for each setting, next to the preview it changes. `API.guidePanelSettings` is `true` from the version that supports this; with an older Worth Preparing, leave them out of its Options rather than keep a second copy.

### Player controls

```lua
API.GuidePanelShown(id)          -- false when the player hid it
API.SetGuidePanelShown(id, shown)
```

The "Show in the Mini Panel" switch at the top of each piece's settings is this one. If your add-on also needs it somewhere else, read and write it through these two functions, so they stay the same switch.

`GuidePanelShown` is also `false` for every piece while the player has "Disable the Mini Panel" ticked (the top of the Mini Panel section). Skip work for a piece that isn't shown.

### Start over

When a dungeon is reset and nobody's add-ons heard it (a leader's reset from outside, an expired copy), every add-on tracking "this run" has to start over together. Worth Preparing owns the button for that and tells every add-on that registered.

```lua
if API.startOver then
	API.RegisterStartOver("loot", function()
		-- drop this run's kills and drops
	end)
end
```

- `API.RegisterStartOver(id, fn)`: what your add-on does when the player starts over. Registering the same `id` again replaces it. Call it any time, not only while loading.
- `API.StartOver()`: runs every registered `fn`, each on its own, so one that errors doesn't stop the rest (its error shows once). It returns how many ran fine. Call it from your own commands if you like; it doesn't ask the player.
- The button is a small arrow at the top left of the Mini Panel. It shows only inside a dungeon, and only when at least one add-on has registered. It asks the player to confirm, and is greyed out in combat. `/wprep startover` does the same.
- Worth Preparing doesn't track runs or spot resets itself. Your add-on keeps its own (the "has been reset" message, group shares).

### Older add-ons

A piece registered without `kind` (the 0.3 contract) is a section at order 500 that handles its own gap under the panel's title. Pieces with `kind` get that gap from Worth Preparing.

## Everything else

| Function | What it does |
|---|---|
| `API.RegisterTab(spec)` | A tab in the main window. `id`, `label`, `build(content)` once, `refresh()` while it shows, `addon`, `version`, `debug()` for `/wprep debug`, and `perCharacter = true` for a tab about one character (see Viewing another character). |
| `API.RegisterOptions(spec)` | An options page. `id`, `label`, `build(page)` returning the height it used, `addon`. |
| `API.RegisterChangelog(spec)` | Your patch notes in About. `id`, `label`, `addon`, `entries` (newest first, the shape of Worth Preparing's own). |
| `API.RegisterTour(id, steps, intro)` | A tour. `id` like `"loot:intro"`. `intro = true` offers it once to people who already had Worth Preparing. |
| `API.AddTourSteps(tourID, steps, before)` | Steps added to one of Worth Preparing's tours. |
| `API.RegisterTourTarget(name, target)` | A frame a tour step can point at. Prefix the name with your id. |
| `API.ShowTab(id)` | Opens a main window tab. |
| `API.RefreshGuideWindow()`, `API.ShowGuideWindow()` | Redraws the Mini Panel soon, or brings it back after the player closed it. |
| `API.Refresh()` | A coalesced refresh of the whole window. |
| `API.CurrentDungeons()` | The dungeons you're standing in (each wing for an instance with several, the one you're most likely in first), `{}` outside. |
| `API.CurrentWing()` | The wing you're in, only when it's known for sure (Scarlet Monastery, from the room you're in or the door you came through), else `nil`. Check it exists before calling: Worth Preparing 0.5.1 and older don't have it. |
| `API.RegisterWingChanged(id, fn)` | Calls `fn(wing)` each time the wing you're in becomes known or changes: on entering, on a room change, or seconds later when it's worked out from what you fight (no event fires then). Registering the same `id` again replaces `fn`. Check it exists first: added in 0.5.3. |
| `API.Dungeons()`, `API.SelectedDungeon()`, `API.SelectDungeon(name)`, `API.FindDungeon(query)` | The dungeon list and the one open in the Dungeons tab. |
| `API.IsAroundLevel(name, level)`, `API.Verdict(name, key)` | Worth Preparing's "around my level" rule and its verdict for a dungeon. `key` is optional: a saved character's key gives its verdict as of its last logout, and an unknown one gives `nil`. |
| `API.DungeonArt(name)` | The Blizzard art Worth Preparing shows for a dungeon, or `nil`. |
| `API.ChatAllowed()` | Worth Preparing's "Show messages in chat" option. Check it before printing. |
| `API.ShowFullNames()` | Worth Preparing's "Show full character names" option (Options, Characters): `true` to show first name and surname, `false` for the first name alone (full when two share one). Read-only, safe in combat. |
| `API.PlayerLevel()` | The player's level. |
| `API.UI` | Worth Preparing's widgets and theme painters, so your frames match every theme. |

## Viewing another character

The main window has one "Viewing" picker, at the right end of the tab bar. It starts on the character you're playing each time the window opens. A Roster cell sets it too.

- Register your tab with `perCharacter = true` and the picker shows on it. It's hidden on tabs without the flag.
- `API.ViewingCharacter()` is `nil` while the picker is on the character playing. Otherwise it's a copy of `{ key, name, class, level, faction, updated }`: `key` is the character's GUID, the same key Worth Preparing stores it under; `class` is the file name (`"WARRIOR"`); `updated` is the time of its last logout. Changing it doesn't touch Worth Preparing.
- Picking a character refreshes the window, so your tab's `refresh()` runs. Read `API.ViewingCharacter()` there; no event is needed.
- Decide for yourself what follows the picker. Anything about the world right now (the Mini Panel, chat, what's in your bags) should stay with the character playing.
- Check `API.ViewingCharacter` exists before using it; older versions don't have it, and ignore `perCharacter`.
