# Border Watch

A small guild addon for WoW Forever.

- **Home**: message of the day, guild information, who's online, upcoming events, plus Guild Rules, Ranks Info and Events Info pages that officers can edit.

- **Roster**: Blizzard's guild roster rebuilt inside Border Watch: name, level, class, rank, zone, note and last online, with sortable columns, search and a Show offline toggle. Click a member for the pop-out: public and officer notes (read only, the game won't let addons change them), whisper, invite, their Border Watch professions, their Player notes (officers) and their Total RP 3 profile. Promote, demote and remove stay in Blizzard's guild window (the **Guild window** button opens it).
- **Total RP 3** (optional): if you have Total RP 3, the Roster pop-out has a **TRP Profile** button that opens the member's roleplay profile in Total RP 3's own window. **Request TRP** asks an online member for their profile if you haven't seen it yet. Border Watch only reads what Total RP 3 already has on your computer.
- **Professions**: grouped by profession, with the highest skill listed first. Click a header to fold it. Opening a profession window shares your recipes. Search a recipe name, or a profession name, to see who can craft it. **Recipes** lists everything a member knows, and **Open** shows their actual profession window, the same as clicking their profession link in chat.
- **Guild Bank**: a copy of the real guild vault, with the same tabs and the same 98-slot grid. It updates whenever anyone with the addon opens the vault. Search fades out non-matching slots. Click an item to request it, or shift-click to link it. List view gives a searchable list that also covers bank alts.
- **Requests**: inside the Guild Bank tab. Click an item in the vault, or use + New request in the requests window. Officers open **Requests** to mark requests done or denied. Members open **My requests** to see or cancel their own.
- **Promotions**: three sections.
  - **Members**: a checklist for every member, built from the rank sheet. Day counts and event attendance are tracked automatically. Officers tick off RP events, Discord, council votes and similar items, and can adjust the counters with +/-. Members pick the rank they're going for, and a "Ready only" filter shows who can be promoted.
  - **Events**: upcoming guild events from the in-game calendar (sign up in the calendar). Officers press **Log event** to record whoever is in their party or raid, and that counts toward promotions. Logged attendance is listed below.
  - **Player notes** (officers only): timestamped notes per member, each opened in its own window. The same notes also show in the Roster pop-out, and you can add or delete them from either place. These go out only over the guild's officer channel, so they never reach a non-officer's computer.
- **Recruitment** (officers only): preset messages shared among officers. Officers can add, edit, delete and post them. Post sends the message straight to the channel from your click, like a macro. Each channel has its own 5-minute cooldown, shared across the guild. Zone channels count per zone, so General in the Barrens and General in Orgrimmar are tracked separately. Pick a channel from the dropdown, then hit Post on a message or Post next message to rotate through them. A reminder pops up on a timer, and when anyone posts, everyone's timer resets.
- **Officers** (officers only): tools for running the guild.
  - **Strikes**: log a rule strike against a member (which rule, from the Guild Rules page, and what happened). At 3 strikes Border Watch offers **Remove + blacklist**, which removes them from the guild from your click (like typing /gremove) and adds them to the blacklist. Members' strikes also show on the **Strikes** button in the Roster pop-out.
  - **Blacklist**: players who aren't welcome back, with the reason and who added them. Officers get a warning when one of them joins the guild, is invited, or is found on the roster.
  - **Welcome messages**: a shared list, like recruitment messages. When someone joins, officers get a popup to welcome them in guild chat with the next message ({name} = the new member). Once one officer has welcomed them, everyone else's popup closes. Each officer can turn the popup off.
  - Strikes and the blacklist travel only over the guild's officer channel, like Player notes, so they never reach a non-officer's computer.

## Welcome tour
The first time you open Border Watch it walks you through every tab, starting with Home. The text adapts to your rank, so officers see the officer tools and everyone else sees only what applies to them. Replay it from the **Take the tour** button on the Options page.

## Guild window
Blizzard's guild window gets a **Border Watch** button. Turn on docking and Border Watch opens beside the guild window and closes with it.

## Options
Click the **Options** button in the title bar, or type `/bbw options`. Everything lives there:
- **Appearance**: theme (Blizzard or Dark; reload your UI after switching) and window scale with the -/+ buttons.
- **Guild window**: open Border Watch beside the guild window (J) and close it with that window.
- **Sync**: **Sync now** (once every 2 minutes; automatic syncing is not limited), **Ping guild** to see who has Border Watch.
- **Notifications**: size, unlock to drag them, test, reset position.
- **Integrations**: Total RP 3 on/off. It is always listed, and locked when Total RP 3 isn't installed.
- **Guild bank**: mark this character as a bank alt.
- **Officers**: bank request popup, recruitment reminders, and a backup "ranks 0 to N count as officers" setting.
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
| `/bbw help` | List the commands |

Everything else that used to be a command is now a button or tick in Options.

## Ranks and requirements
Everything comes from `Ranks.lua`: which ranks count as officers, what each rank needs, and which class fits which path. Rank names there must match your in-game rank names exactly. When someone's in-game rank changes, their progress restarts for the new rank on its own.

Day counts begin when the addon first sees someone at their current rank, and an asterisk marks them as estimated. Officers can type the real date into "Rank since", or use the +/- buttons on any counter to fix days or events the addon missed. The +/- buttons never change the Rank since date.

## How syncing works
Data goes over hidden guild addon messages. At login you say hello, and whoever is online sends back what they know, including data from members who are offline right now. Messages wait in a queue while you're in combat or inside an instance, because the Midnight-era rules block them there.

## Notes and limits
- Blizzard doesn't let addons post in public channels on a timer. A post has to come from a click or a typed command, so you get a reminder instead of auto-posting. To change the cooldown, edit `R.COOLDOWN` in Recruit.lua.
- Bank requests and promotion edits are only accepted from officer ranks. Other data, like profession lists, is trusted from anyone in the guild.
- If two officers edit the same member at the same moment, the later edit replaces the earlier one.
- If the game marks the addon as out of date, change `## Interface:` in `BorderWatch.toc` to the number the game expects. Type `/dump select(4, GetBuildInfo())` in-game to see it.
