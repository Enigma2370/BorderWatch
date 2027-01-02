# Border Watch

A small guild addon for WoW Forever.

- **Home**: message of the day, guild information, who's online (click a name for their details, right-click to whisper), upcoming events, plus Guild Rules and Ranks Info pages that officers can edit.
- **Roster**: Blizzard's guild roster rebuilt inside Border Watch: name, level, class, rank, zone, note and last online, with sortable columns, search and a Show offline toggle. Click a member for their details, in a narrow panel docked beside the Border Watch window (like the guild window's own member details): zone, rank, last online, public and officer notes (read only, the game won't let addons change them), their Border Watch professions, Whisper and Invite, and for officers a **Player note** (one private note per member, shown and edited like the two notes above: click it to edit; only officers can see it, and it's sent only over the officer channel) and their **Strikes**. Promote, demote and remove are done in Blizzard's guild window (J).
  - **My Rank** (members), next to the search box: your checklist for the next rank. Day counts and event attendance are tracked automatically, and you pick the rank you're going for.
- **Events**: the guild's schedule, for everyone.
  - **Information**: what each kind of guild event is (Patrol Night, Raid Night, Ring of Honor, Camp Social and the promotion events to start with): type, length, usual location, requirements and a description. Officers create, edit and order them (Move up / Move down), and **Schedule** an event from one, then fill in that night's details. Descriptions and details can be formatted like the Home pages (headings, gold/grey/coloured text, centred lines, bullets) with the buttons above the text box, and scroll when they're long.
  - **Upcoming**: click an event for when and where it is, who's hosting, the details for that night and what kind of event it is, and who's coming. Sign up with **Going**, **Maybe** or **Can't go**; you get a reminder 15 minutes before events you signed up for. Guild calendar events are listed too. Officers schedule events, edit or cancel them, and **Log attendance** from the Going list (it counts toward promotions).
  - **Attendance** (officers): logged attendance, and logging from the in-game calendar.
- **Raiding**: **Reserves**, soft reserves for raids. It uses ordinary whispers, not addon sync, so raiders without Border Watch can do everything, inside the raid too (see *Soft reserves* below).
- **Crafting**: guild professions, grouped by profession, with the highest skill listed first. Click a header to fold it. Opening a profession window shares your recipes. Search a recipe name, or a profession name, to see who can craft it. **Recipes** lists everything a member knows, and **Open** shows their actual profession window, the same as clicking their profession link in chat.
- **Bank**: a copy of the real guild vault, laid out like Blizzard's guild bank: tab buttons along the top (hover for the name), the tab's name in a banner, and the same 98-slot grid. It updates whenever anyone with the addon opens the vault. Search fades out non-matching slots. Click an item to request it, or shift-click to link it.
  - **Requests**: click an item in the vault, or use + New request in the requests window. Officers open **Requests** to mark requests done or denied. Members open **My requests** to see or cancel their own.
- **Officers** (officers only): everything for running the guild.
  - **Recruitment**, in two parts:
    - **Shouts**: preset recruitment messages shared among officers, who can add, edit, delete and post them. Post sends the message straight to the channel from your click, like a macro. Each channel has its own 5-minute cooldown, shared across the guild (zone channels count per zone). Pick a channel, then hit Post on a message or Post next message to rotate through them. A reminder pops up on a timer, and when anyone posts, everyone's timer resets.
    - **Welcome**: a shared list of welcome messages. When someone joins, officers get a popup to welcome them in guild chat with the next message ({name} = the new member). Once one officer has welcomed them, everyone else's popup closes. Each officer can turn the popup off.
  - **Promotions**: a checklist for every member, built from your guild's rank setup. **Edit ranks...** opens the rank editor (see *Ranks and requirements* below). Officers tick off Discord, council votes and similar items, adjust counters with +/-, and pick a member's path. "Ready only" shows who can be promoted.
  - **Rulebreakers**: log a rule strike against a member (which rule, and what happened; only rules 1-4 can be picked, set in `Ranks.lua`). At 3 strikes Border Watch offers **Remove + blacklist**, which removes them from the guild from your click (like typing /gremove) and adds them to the blacklist. Below, the blacklist: players who aren't welcome back. Officers are warned when one of them joins the guild, is invited, or is on the roster.
  - Strikes and the blacklist travel only over the guild's officer channel, like the Player note, so they never reach a non-officer's computer.

## Welcome tour
The first time you open Border Watch it walks you through every tab, starting with Home. The text adapts to your rank, so officers see the officer tools and everyone else sees only what applies to them. Replay it from the **Take the tour** button on the Options page.

## Guild window
Blizzard's guild window gets a **Border Watch** button. Turn on docking and Border Watch opens beside the guild window and closes with it.

## Options
Click the **Options** button in the title bar, or type `/bbw options`. Everything lives there:
- **Appearance**: theme (Blizzard or Dark; reload your UI after switching), window scale with the -/+ buttons, whether Border Watch opens beside the guild window (J) and closes with it, and whether the guild window opens **Minimized** or **Maximized** (the same setting as Blizzard's own minimize button; it applies the next time the guild window opens).
- **Sync**: **Sync now** (once every 2 minutes; automatic syncing is not limited), **Ping guild** to see who has Border Watch.
- **Notifications** (hidden during combat, then shown once it ends): size, **Unlock position** (shows the anchor so you can drag notifications into place; press again to lock), test, reset position, and **Tell me in chat when a newer version is out** (on by default: Border Watch compares versions with guildmates' addons and reminds you in chat each login until you update).
- **Officers** (officers only): bank request popup, recruitment reminders, and a backup "ranks 0 to N count as officers" setting.
- **Guild map**: **Share my position with the guild** and **Show guildmates on the world map** (both on by default). Guildmates show as class-coloured dots on the world map, with name, level, rank and zone on hover. Your position is sent only to your guild, every 10 seconds while you move, and never from inside a dungeon, raid or battleground. It uses OpenMap's location messages, so Border Watch and OpenMap users see each other. If you have OpenMap installed, OpenMap does the sharing (its own "Share where you are" setting) and the drawing, and these two settings do nothing.
- **Help and troubleshooting**: replay the tour, sync status, calendar check, last bank scan, reset profession data.

## Install
1. Delete any old `BorderWatch` folder.
2. Copy the new `BorderWatch` folder into `World of Warcraft\_forever_\Interface\AddOns\`. The path should end in `AddOns\BorderWatch\BorderWatch.toc`.
3. Fully restart the game. A /reload doesn't pick up a changed .toc file.

Every guild member needs the addon for syncing to work. The version in the window title comes from the code itself, so it always shows what's actually running.

## Commands
| Command | What it does |
|---|---|
| `/bbw` | Open or close the window (it's also in the minimap addon menu) |
| `/bbw options` | Open the Options page |
| `/bbw sr` | Open Raiding > Reserves. `/bbw sr` followed by any command below does the same as whispering it |
| `/bbw help` | List the commands |

Everything else that used to be a command is now a button or tick in Options.

## Soft reserves
The raid leader or an assistant picks the raid under **Raiding > Reserves** and presses **Open reserves**. Their game keeps the list (it survives a reload or a disconnect), so they should stay in the raid. Raids of 20 or more get 2 reserves each, smaller ones 1; the "each" button changes it.

Anyone in the raid, with or without Border Watch, whispers the raid leader or an assistant who has it:

| Whisper | What it does |
|---|---|
| `!sr [item]` | Reserve an item, by link or name (part of the name is enough if only one item fits). The answer says who you're against and how many reserves you have left |
| `!sr check [item]` | Who has reserved an item, without reserving it |
| `!sr list` | Your reserves, who you're against for each, and how many you have left |
| `!sr left` | How many reserves you have left |
| `!sr remove [item]` / `!sr clear` | Give one back / all of them |
| `!sr all` | Everyone's reserves |
| `!sr help` | The commands |

Raid leader and assistants can also whisper `!sr lock`, `!sr unlock`, `!sr set Name [item]` and `!sr unset Name [item]`, or use the buttons. Whispers to an assistant who isn't keeping the list are passed on, and the answer comes from whoever is. Border Watch users get the same through the window; **Refresh** asks for the whole list.

- **Loot order**: reserves, then main spec, then off spec. A lone reserve wins without a roll. Main spec is `/roll`, off spec is `/roll 99`. On main spec, fewer +1s beats a higher roll. Winning on main spec is a +1; winning a reserve or on off spec isn't. +1s are cleared when the raid ends.
- **Loot window**: opens when the list keeper opens a boss's loot (or press **Dropped** beside an item under By item). It calls for rolls, reads them, ranks them and announces the winner. **Someone else** gives an item to anyone by hand, and **Undo** takes it back. It keeps the record; hand the item over from the game's own loot window.
- **Boss fights**: the game hides chat from addons and stops them sending it. Answers wait and go out after the fight. Whispers sent during it can't be read, so the raid is asked to send them again.
- The loot lists are in `RaidLoot.lua`.

## Ranks and requirements
Every guild sets up its own ranks in game: **Officers > Promotions > Edit ranks...** (officers only). Your guild's ranks are listed from the game, highest first. For each rank you choose:
- whether it's an **officer rank** (sees the Officers tab and can change promotions, strikes and so on),
- which ranks it **can be promoted to** (more than one means members pick a path),
- which **classes suit it** (optional; used to suggest a path),
- its **requirements** for the next rank: *days in the guild*, *days at this rank*, *events attended*, *events in a row*, or *officer ticks it off* (anything else: joined the Discord, passed a council vote...). Each gets its own description.

Nothing changes until you press **Save**, which shares the setup with everyone in the guild. **Start over...** begins again from your guild's own ranks or from the Barrens Border Watch example. A new guild starts with that example if its rank names match it, otherwise with its own ranks and no requirements.

Strike rules and the strike limit are still set in `Ranks.lua`.

Day counts begin when the addon first sees someone at their current rank, and an asterisk marks them as estimated. Officers can type the real date into "Rank since", or use the +/- buttons on any counter to fix days or events the addon missed. The +/- buttons never change the Rank since date.

## How syncing works
Data goes over hidden guild addon messages. At login you say hello, and whoever is online sends back what they know, including data from members who are offline right now. Messages wait in a queue while you're in combat or inside an instance, because the Midnight-era rules block them there.

## Notes and limits
- Blizzard doesn't let addons post in public channels on a timer. A post has to come from a click or a typed command, so you get a reminder instead of auto-posting. To change the cooldown, edit `R.COOLDOWN` in Recruit.lua.
- Bank requests and promotion edits are only accepted from officer ranks. Other data, like profession lists, is trusted from anyone in the guild.
- If two officers edit the same member at the same moment, the later edit replaces the earlier one.
- If the game marks the addon as out of date, change `## Interface:` in `BorderWatch.toc` to the number the game expects. Type `/dump select(4, GetBuildInfo())` in-game to see it.
