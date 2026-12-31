<img width="1445" height="934" alt="Screenshot 2026-10-31 at 19 11 43" src="https://github.com/user-attachments/assets/98b41954-c9ba-4b1c-bb37-85df95ae6a29" />

# AllForOne

A minimal, PvP-focused UI for World of Warcraft 3.3.5 (Wrath of the Lich King).

### Install
1. Download this repository (**Code → Download ZIP**) and unzip it.
2. Put the unzipped folder into `World of Warcraft/Interface/AddOns/` and **rename it to `AllForOne`**. WoW only loads an addon whose folder name matches its `.toc` file (`AllForOne.toc`), so a folder called `OneForAll-main` won't load.
3. If you installed an earlier test version, delete any old `MinimalPvP` folder there.
4. Restart the game (or `/reload`) and enable **AllForOne** on the character screen.
5. Type `/afo test` to see every frame with sample arena data.

**Updating:** after replacing the addon files with a newer version, fully restart the game (exit and launch again). A `/reload` doesn't pick up files that are new in that version.

**Reloading in combat:** WoW locks unit frames and action bars during combat, so if you `/reload` mid-fight (e.g. on a training dummy) the UI loads as soon as combat ends.

### What's on screen
- **Left:** you, then your party, each with PvP trinket, health/power, class icon, pet bar, cast bar, and dispellable / CC debuffs. Your class resource sits right above your own frame (Death Knight runes, Shaman totems with timers, Druid mana in cat/bear form, Warlock soul shards).
- **Who targets whom:** top left of every frame (left of the cast bar): the icon + name of who that player is targeting (`YOU` when it's you; a long name ends in "...").
- **Drinking:** a player who is drinking shows `DRINKING` instead of their health %.
- **Right:** arena enemies 1–5, mirrored: spec, health/power, trinket, pet bar, cast bar, diminishing-returns tracker. Right-click an enemy frame to set focus.
- **Cooldowns in one block per team:** under the last frame of each side (your team on the left, the enemy team on the right) — one line per player: a small class icon, then all their tracked cooldowns, on cooldown or ready. No cap: up to 7 fit under the frame width, more carry on toward the middle of the screen. Your own line is off (you see yours on your action bars); turn on **Your cooldowns under your own frame** in `/afo` → ARENA to bring it back. The frames themselves are shorter: on top of each frame, **who they target** (left) and the **cast bar with its spell icon** (right); then the bars; then the pet bar. The cast bar and pet bar are exactly as wide as the health bar.
- **Center:** target frame (cast bar, your debuffs, dispellable buffs, combo points), target of target, focus with cast bar, your cast bar. The middle of the screen stays clear for your character.
- **Swing timer:** two thin bars under your cast bar (main hand, off hand) while you auto-attack; Auto Shot / wand Shoot for ranged. Handles dual-wield, parry haste, Heroic Strike/Cleave/Maul/Raptor Strike, Slam and haste changes.
- **Next to your character:** proc alerts (Fingers of Frost, Hot Streak, Predator's Swiftness, …) and a loss-of-control alert when you are CC'd.
- **Nameplates:** a framed health bar with a thin cast strip joined underneath (it fills for every enemy cast, with the spell's icon on the right), the class icon on the left, health and percentage inside the bar (`23.1k · 74%`), arena number, your debuffs, big CC from anyone, combo points. Friendly plates look the same but always green, with **light blue names** for your party/raid and friends; friendly pets are blue. NPCs and pets show their **real face** (Blizzard portrait) once you've targeted or moused over one (remembered until you reload). Totems (Tremor, Grounding, Earthbind…) get half-size plates with the totem's icon.
- **Bars everywhere** share one look: a softened class / reaction color with a glossy top and darker bottom.
- **Bottom:** 3 action bars in the middle (bar 1 at the bottom, bar 2 above, bar 3 on top) with the XP/rep bar under them; stance/forms/auras above their left corner (shamans: the totem bar there — Call of the Elements, the 4 totem slots, Totemic Recall — movable as "TOTEM BAR") and the pet bar above their right corner; 2 vertical bars bottom-right above bags and game menu (faded until hovered). Your Blizzard keybinds keep working. Button icons turn **red** when your target is out of range for that spell, **blue** when you don't have enough mana / rage / energy / runic power, and **dark** when it can't be used right now; this works for macros too (turn it off in `/afo` settings).
- **Cast on key press** (on by default, like SnowfallKeyPress): bar keys act the moment you press them, not when you let go — bar 1 (also in Cat / Bear Form, Stealth, stances), bars 2–5, stances / forms, pet bar and extra macros. In a vehicle the vehicle bar works as usual. Turn it off in settings (`Cast on key press`). Your saved keybinds aren't changed. If you also use SnowfallKeyPress, turn one of them off.
- **Top:** arena bar with map, bracket, match timer and players alive (`3 v 3`); the gates countdown is shown inside that bar (`GATES 0:31`), also in battlegrounds; buffs (up to 16) and debuffs (up to 8) next to a square minimap (north always up: your arrow turns, not the map; mouse wheel zooms) with small tracking, calendar, world map and addon buttons, clock and latency under it. The addon button (gear, with a count) opens a dropdown holding every other addon's minimap button, so they don't clutter the map; Esc or another click closes it.

### Kill target helper (arena 2s, 3s, solo queue)
Puts a **red cross** right next to the health % of the enemy to kill (on their frame and nameplate) and, when it matters, a **blue square** on their healer to crowd-control. When the target should change, the cross simply moves. Hover an enemy frame to see the reasons.
- **Raises an enemy's score:** low health, PvP trinket used, big defensives on cooldown (Divine Shield, Ice Block, Cloak, Evasion, Pain Suppression, Barkskin, Shield Wall, Deterrence, Icebound Fortitude...), their healer's protection on cooldown (Pain Suppression, Guardian Spirit, Hand of Sacrifice, Hand of Protection: nobody can save the others with it), a class/spec with few escapes, no stun diminishing returns yet, their healer crowd-controlled. In 2s a healer next to a very tanky partner leans toward KILL; a drinking healer gets pushed up.
- **Your team counts too:**
  - **who your teammates are hitting:** an enemy your teammates target scores higher, and the cross moves to them even when another target is only a bit better (you and your healer don't count: you may be targeting someone to crowd-control them);
  - a Priest (Mass Dispel) or Warrior (Shattering Throw) on your team makes Ice Block and Divine Shield removable, **while they're alive and the spell is off cooldown**: Mages and Paladins score higher, and when one of them blocks or bubbles, the cross **stays** on them and the tooltip says what to use (otherwise it swaps);
  - two or more melee on your team: cloth targets (Mage, Warlock, Priest) score higher;
  - **your kind of damage:** defensives that only stop spells (Cloak of Shadows, Anti-Magic Shell) or only physical damage (Evasion, Hand of Protection) count by how much of your team's damage they stop — Cloak means little to a melee team, and against a team doing only spell damage Cloak counts as an immunity; Hand of Protection doesn't count as an immunity against a caster team.
- **Lowers it:** a defensive up right now. Immune (Divine Shield, Ice Block, Deterrence, Hand of Protection, **Cyclone**) means **SWAP**: the mark moves to someone else at once, and **comes back** as soon as the immunity ends (unless someone else is clearly better by then).
- **CC** goes on their healer when your kill target drops under 60%.
- It doesn't flip back and forth: a new target has to be clearly better before the mark moves.
- **Party announce:** short messages in party chat. `Kill Warrior` once the helper knows enough — whichever comes first: **every enemy's spec is known**, **the fight starts** (first hit or debuff between the teams), or **10 seconds** after the gates open (never in the starting room). Until then the cross simply follows the best score, so the call uses everything known by then. When it later suggests another target, the cross moves, and `Switch Priest` is only sent once **you** target that enemy (with two of the same class it adds the name: `Kill Grimtusk Warrior`), so the party follows your actual swap. If a teammate also runs AllForOne and just called it, you stay quiet.
- Turn the helper or the announcements off in `/afo` settings (ARENA).
- It's a strong hint, not an order: it can't see positioning or line of sight, and the enemy spec is only known once they cast something spec-specific.

### Arena analyzer
Every arena you play is recorded from the combat log. When the match ends a small popup shows the result and how many big mistakes there were; **OPEN REPORT** (or `/afo arena`) opens the report. Each character keeps its own history: the **last 50 arenas** of the character you're playing; older ones are deleted automatically.

**The report** — no paragraphs, one line per thing that happened, in order: `time · who · what`.
- **Top:** result, map, bracket, length; both teams with specs; who died first and why (damage in the last 10 seconds, crowd control during the kill, no defensive or trinket used).
- **Every tracked cooldown of both teams** (the same list as the cooldown icons: defensives, burst, interrupts, stuns, crowd control breakers, racials), with the spell's icon:
  - on someone else: `Pain Suppression on you`, `Kick on Lumen`
  - defensives show the health of whoever they protect: `Ice Block (28%)`
  - interrupts say what they stopped: `Kick on Lumen: interrupted Flash Heal`
  - pets count for their owner (a Felhunter's Spell Lock shows as the warlock's)
- **Crowd control** landing on any player, with how long it lasted: `Cyclone on you: 6.0s`, `Polymorph on Vex: broken after 1.2s` (Cyclone, Polymorph, Sap, Fear, Seduction, Hibernate, Mind Control, Banish, Cheap Shot, Freezing Trap…). Crowd control on the cooldown list keeps its cooldown line and gets the time too: `Blind on Grimtusk: 10.0s`. Talent procs (Impact) are left out.
- **Trinkets** with the crowd control they broke: `Trinket: Kidney Shot`.
- **Deaths**, and under each of your team's deaths its last 10 seconds: damage by spell and source, crowd control, cooldowns used, trinket.
- **Big mistakes in orange** (on the cooldown's own line when there is one):
  - trinket with no crowd control, on a root/silence/disarm, or with under 1.5s left
  - sat in a long crowd control with your trinket ready while a teammate was under 30%
  - died with your trinket or a life-saving defensive ready
  - big defensive used above 70% health with little damage coming in
  - your interrupts that missed: dodged / parried / immune, or no cast to stop
  - your crowd control immune, reflected or grounded, broken early by your team, or overlapping a teammate's (slows / snares and Deep Freeze on a stun-immune target never count)

Matches saved before this report show their old short timeline and their big mistakes.

Players and classes in a saved match come from the battleground scoreboard at the end, so leftover enemies from the previous match never get mixed in.

**Enemy history** — the analyzer remembers what each enemy player did in your stored matches (died first, wasted trinket, died with defensives up, used defensives early). Once you've faced someone twice, the kill target helper gives them a small bonus (at most +10) for **how they play** — trinkets early, dies with defensives up, uses defensives early — and shows why; whether they died doesn't count (that mostly says who your team went for, and would make the helper call the same player again and again). A note appears under known enemies (`faced 5× · died first 4×`). Newer games count more; since it's built from the stored 50 matches, it ages out with them.

`/afo arena test` shows a sample report; `/afo arena reset` (twice) deletes this character's history. Settings: ARENA → *Arena analyzer* and *Report popup after each arena*.

Limits: only what the combat log shows within about 50 yards; no line of sight or positioning; notes are hints, not a grade.

### Record arenas automatically with OBS
Addons can't talk to other programs, so AllForOne gives OBS a signal it can see: with **Record arenas with OBS** on (`/afo` → ARENA), a tiny **magenta square** (about 12 pixels) sits in the **top-left corner** of the game while you're in an arena — from the starting room until you leave — and nowhere else. It stays when you hide the interface (Alt+Z). The free OBS plugin **Advanced Scene Switcher** watches that corner and starts / stops recording: one video per arena, nothing to press. (OBS 30 or newer on Mac.)

One-time setup:
1. Install **Advanced Scene Switcher** for OBS and restart OBS.
2. In WoW turn on **Record arenas with OBS**, then type `/afo test`: the square shows (test mode shows it so you can set OBS up without queueing).
3. In OBS: **Tools → Advanced Scene Switcher → Macros**, add a macro (`+`), name it `Arena`.
4. **Condition:** type **Video** → your WoW capture source → the **color** check → color `#FF00FF` (magenta). Turn on checking **only an area** and select the top-left corner around the square (a bit bigger than it). Set how much of that area must be the color to about 50%.
5. **Actions:** **Recording → Start recording**. **Else actions:** **Recording → Stop recording**.
6. Tick **Perform actions only on condition change**.
7. Check it: `/afo test` off → recording stops; `/afo test` on → it starts. Turn test mode off, and that's it.

Your WoW capture must include the corner (don't crop it out). OBS has to be open to record.

### Battlegrounds
- **Raid frames:** in a battleground (or any raid) the party rows on the left hide and a compact grid takes their place under your own frame: one column per group (in Alterac Valley and Isle of Conquest: 10 players per column, so 40 players fit in 4 columns), class-colored health, the most important debuff on each player (crowd control first, then anything you can dispel), a white ring on your target, faded when out of range. Left-click targets, right-click opens the usual raid menu. Move it as "RAID / BATTLEGROUND"; turn it off in `/afo` settings.
- **Flag carriers (Warsong Gulch, Eye of the Storm):** two rows under the minimap: **EFC** (enemy carrying your flag) and **FFC** (your carrier) with class color, health when known (raid member, or an enemy you target/focus/mouse over) and how long they've held it. Click a row to target that carrier. WoW doesn't let addons change click targets during combat, so if a carrier changes mid-fight, the click updates once you leave combat.
- **Score:** Blizzard's battleground score at the top is movable ("BATTLEGROUND SCORE") and uses the UI font.
- **Capture timers:** bases, towers and graveyards being taken (Arathi Basin, Isle of Conquest: 1 min; Alterac Valley: 4 min) count down under the score in the capturing faction's color.
- **Gates countdown** also works in battlegrounds (in a small bar at the top, gone once the gates open).
- **Arenas after a battleground:** arenas always use the party rows, even if you come straight from a raid or the server puts the arena team in a raid group.
- `/afo test bg` shows a sample battleground (raid grid, flag carriers, timers).
- Flag, capture and countdown events come from the English system messages, so they need an English game client.

### Combat meter (Details!-style)
A damage / healing meter in the top-left corner, styled like Details!.
- **Title bar:** the display (e.g. **DAMAGE DONE**) with the segment and fight time next to it, and gold buttons on the right: **segment** (CURRENT, OVERALL and your last 10 fights, named after the enemy that took the most damage), **display** (Damage Done, DPS, Damage Taken, Healing Done, HPS, Overhealing, Dispels, Interrupts, Deaths), **reset** and **lock**.
- **Rows:** spec icon (class icon until the spec is known), `1. Name`, then `total (per second/s, percent)`, e.g. `112.0K (6.2K/s, 100%)`; DPS / HPS put the per-second number first. **Per second counts each player's active time** (like Details / Recount): only the time they were actually hitting or healing — a pause of more than 3.5 seconds, like standing at a training dummy between pulls, doesn't drag it down. Hover a row for that player's top spells; click it for a breakdown window (amount, share, hits, crit %).
- **Counts** you, your party / raid and your pets and summons (Mirror Image, Feral Spirit, Gargoyle, Treants count for their owner). Damage without overkill or friendly fire, healing without overheal; dispels list what was removed, interrupts what was stopped, deaths the killing blow.
- **Window:** drag the title to move it, drag the bottom-right corner to resize, mouse wheel or the scrollbar to scroll; the padlock locks it (gold = locked). With no data only the title row shows. OVERALL is kept per character until you reset it.
- Hover the title for what the meter has received (useful if it ever stays empty). Turn it off in `/afo` settings ("Combat meter").

### Arena announcements
In arena (with a party), short lines in party chat: `I'm stunned - Kidney Shot 6s`, `Shade is feared - Psychic Scream 8s`, `Polymorph on Vex 8s` (your CC, real duration incl. diminishing returns), `Trinket used` / `Shade used trinket`. Roots and anything under 2 seconds are skipped. Settings: ARENA → *Announce crowd control in party chat*.

### Chat
- Web addresses in chat (`https://…`, `www.…`, `discord.gg/…`, `warmane.com`) become blue `[links]`; click one and a box opens with it selected for Ctrl+C.
- A dark background behind the chat (adjustable), a solid typing box with an edge in the channel's color, and the quest tracker above the chat (hidden in arena / battlegrounds).

### Extra macros (more than the game's 18 + 36)
The game gives each character 18 macro slots plus 36 shared ones, and no addon can add more. Extra macros live in AllForOne instead, so you can make as many as you want (per character), and a whole macro isn't limited to 255 characters (each line still is).
- **Open:** `/afo macros`, the **EXTRA MACROS** button in `/afo` settings, or **More macros** next to the game's macro window.
- **Write** a name and the macro text on the right. It's saved as you type, and it's in effect half a second later (or right after combat; macros can't be changed in combat).
- **PUT ON A BAR:** then click any action bar button (bars 1–5). A macro can be on as many buttons as you like: put it on another one the same way, drag it off a button to take it off just there, or **TAKE OFF BARS** to clear them all. AllForOne draws the macro's button on top of that slot: the icon of its `#showtooltip` or first `/cast` / `/use` spell, cooldown, red / blue range and power colors, keybind and name. The slot's keybind now runs the macro. **TAKE OFF BAR** gives the slot back.
- **Bar 1 works like normal macros:** placed while you're in Cat Form, Bear Form, Stealth or a stance, the macro belongs to that form's page; placed in caster form, to the normal page (and the bar page 1–6 you're on). It and its keybind only show / work while that page is up, also in combat.
- **Each talent spec has its own, like the game's bars:** a macro put on a button in one spec isn't on that button in your other spec. There the button and its keybind are the game's again, and you can put a different macro there. The window names the other spec's places: `Bar 2, button 5 (Restoration)`. A macro's key of its own works in both specs. Macros you placed before this update belong to the spec you're in when you next log in.
- **Drop target:** while you drag, the button under the mouse gets the game's own highlight, like dragging a spell from the spellbook.
- **Swapping, like normal buttons:** put a macro on a button that has a spell, item or normal macro and that one comes onto your cursor (click another button to put it there, or drop it on the ground to remove it). Put it where another extra macro was and that one rides on your mouse until you click a button (right-click leaves it off the bars). Drag a spell from the spellbook (or click with one on the cursor) onto an extra macro's button and the spell goes in, the macro comes onto your mouse.
- **BAR 1 IN EVERY FORM:** off (default) = like normal macros, only on the page you put it on (druids: caster, Cat Form, Cat Form + Prowl and Bear Form are separate pages). On = the macro stays on its bar 1 buttons in every form, with the same key: handy for macros that shift forms. In a vehicle or while mind controlling, bar 1's keys run those abilities, like without AllForOne.
- **`/cast !Prowl`** works like `/cast Prowl` for the icon, cooldown, range color and lit state (the `!` only keeps the spell from being turned off).
- **In combat** macros can't be placed or moved; if a fight starts while you're placing one, it's dropped (still in your list) so every click works again.
- **Order:** drag a macro up or down the list to put it where you like.
- **EXPORT ALL / IMPORT:** export gives you all your extra macros as text (Ctrl+C to copy); paste that into IMPORT on another character (or share it). Importing only adds macros: yours stay as they are, and a name you already have gets " (2)".
- **SET A KEY:** press any key (with Shift / Ctrl / Alt, or mouse buttons 3–5) to run the macro from that key, no button needed. Your saved keybinds aren't changed; AllForOne only takes that key while it runs, and the window tells you what the key did before.

### Vehicles
Vehicle bars (Isle of Conquest siege engines and glaive throwers, Wintergrasp…) and the **Leave** button show normally, in and out of combat; as a passenger the Leave button sits right of action bar 1.

### Settings
Type `/afo` to open the settings window (UI size, class-colored bars, menu opacity, font, which parts of the UI are on, move mode, reset, test mode, procs). It's also under **Interface → AddOns → AllForOne**. `/afo help` lists every command.

### Profiles (save different versions of your UI)
A profile is a snapshot of your whole UI: where every part sits and how big it is, plus everything in the settings window. Profiles are shared by all your characters, so you can set the UI up once and load it on an alt.
- In the settings window (`/afo`), under **PROFILES**: type a name and press **SAVE CURRENT UI**. Saving under an existing name updates it. **LOAD** switches to a profile; **×** deletes it (click twice to confirm). The profile in use is highlighted.
- Or type `/afo profile save Arena 3v3`, `/afo profile load Arena 3v3`, `/afo profile delete Arena 3v3`, `/afo profile list`.
- Loading a profile doesn't save your current UI first, so save it before switching if you want to keep it. Profiles can't be loaded in combat, and font / turned-off parts change after a `/reload`. Your proc list isn't part of a profile; it stays the same in all of them.

### Red error messages
`/afo` → LOOK → **Hide red error messages** turns off the red text in the middle of the screen ("Not enough rage", "Out of range", "Spell is not ready yet"). Yellow information (quest progress, "joined the queue", battleground messages) keeps showing. Off by default; saved in profiles.

### Clicking frames
- **Left-click** any frame: target. **Shift + left-click**: set focus.
- **Right-click** an enemy arena frame: set focus. Right-click your **focus frame**: clear focus. Right-click your own / party / raid frames: the usual menu.
- The menus no longer have "Set Focus" / "Clear Focus": WoW blocks those for addon frames ("AllForOne has been blocked from an action only available to the Blizzard UI").

### Move and resize anything
Type `/afo unlock`. Every part gets a labeled box: drag it to move, use the mouse wheel to resize (50–200%), right-click to put that part back. Type `/afo lock` to finish. Positions are saved per character; `/afo reset` restores the default layout. Moving only works out of combat (a game rule), and combat ends move mode automatically.

### Buff tracker (missing buffs)
Right of the action bars. Type `/afo buffs` (or **CHOOSE BUFFS** in `/afo`) to pick the buffs you want up: your buffs right now and suggestions for your class are listed, **+** adds one. Each tracked buff shows its icon (with time left once it's under 5 minutes); when it's **missing** the icon turns grey with a red edge and a red **!**. Group versions count too (Arcane Brilliance for Arcane Intellect, Prayer of Fortitude, Gift of the Wild, Greater Blessings...). Each character has its own list. **Order:** the icons follow your list in the window — **drag a tracked buff up or down** to set its place (top = first icon: bottom row, left); new buffs go to the bottom. Commands: `/afo buffs add <name or ID>`, `/afo buffs remove <name or ID>`, `/afo buffs reset`.

### Choose which procs to show
Procs appear as glowing icons around your character: icon only (stack count and time left on it), the names are in the proc window. Nothing is tracked until you pick it: type `/afo procs` to open the proc window.

**No limit, and you pick where each one goes:** every tracked proc that's up gets a slot. Each tracked proc in the proc window has a **LEFT / TOP / RIGHT** switch: left and right are a column next to your character (three fit beside you; more go down), top is a row above your character (centered, six per row; more rows go up). **Order:** **drag a tracked proc up or down** to set its order; within each place the icons follow it (sides top to bottom, top row left to right), so a form or stance you track always keeps the same place. New procs go to the bottom of the list, on the left or right while those have fewer than three, otherwise on top. A list from before you could pick gets: 1st left, 2nd right, 3rd left, 4th right, 5th left, 6th right, the rest on top (forms and stances first, then the rest by name, for a list from before the order). **Preview:** `/afo test` shows your tracked procs in their places (with nothing tracked, a sample for your class: one left, one on top, one right); keep the proc window open to see each change right away.
- **Add box:** type a buff name or spell ID and press Enter.
- **Tracked:** your list, with × to remove.
- **Suggested for your class:** common procs for your class, + to add.
- **Your buffs right now:** whatever is on you this moment, + to add (handy when a proc pops and you don't know its exact name).

Each character has its own list (a new character starts from your old shared list, without other classes' procs). Commands also work: `/afo procs add <name or ID>`, `/afo procs remove <name or ID>`, `/afo procs reset` (clears this character's list).

### Commands
| Command | What it does |
|---|---|
| `/afo` | Open the settings window |
| `/afo help` | List every command |
| `/afo profile save/load/delete <name>`, `/afo profile list` | Save and switch versions of your UI |
| `/afo arena` | Arena analyzer (this character's last 50 matches); `test` = sample report, `reset` = delete this character's history |
| `/afo unlock` / `/afo lock` | Move mode on / off |
| `/afo reset` | Put every part back to the default layout |
| `/afo test` | Toggle sample arena data on every frame |
| `/afo test bg` | Sample battleground: raid frames, flag carriers, capture timers |
| `/afo procs` | Open the proc window |
| `/afo buffs` | Open the buff tracker (missing buffs) |
| `/afo macros` | Extra macros: as many as you want, on any action bar button or keys |
| `/afo scale 0.9` | Resize the whole UI (0.5–2) |
| `/afo colors` | Class-colored bars on/off |
| `/afo menu 0.6` | Idle opacity of bags + menu (0–1, default 0.6) |
| `/afo font` | Bundled font on/off (turn off for Cyrillic or Asian names) |
| `/afo nameplates`, `raid`, `actionbars`, `minimap`, `chat` | Turn a module off/on (needs `/reload`) |

### Notes for 3.3.5
- 3.3.5 has no nameplate API, so enemy debuffs on nameplates come from the combat log: exact when the enemy is your target/focus/arena unit, estimated otherwise.
- Enemy spec is detected from deep talents only (31/41/51-point talents and their procs: Haunt, Metamorphosis, Chaos Bolt, Mutilate, Penance…), so hybrid talents like Soul Link never give a wrong spec; until one is seen, no spec is shown.
- Teammates' specs come from their talents (read automatically when they're close, like the inspect window), from the **spec they're playing right now**: a paladin with Retribution as primary and Holy as secondary shows Holy while in Holy. If a teammate switches dual spec (often in the starting room), their talents are read again. If another addon (GearScore...) inspects someone at the same time, that reply is thrown away and the teammate is asked again, so another player's talents never end up on your teammate.
- The arena gates countdown reads the English system messages.
- Font: Barlow Condensed (SIL Open Font License, see `Media/OFL.txt`).
