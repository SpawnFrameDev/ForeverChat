# ForeverChat changelog

## 0.9.2 (2026-12-23)
- Fixed: closing one of ForeverChat's tabs by hand made its messages disappear until you reloaded. They now go back to General right away. The same goes for a message type you untick in a tab.
- Fixed: ForeverChat could take over a chat tab you made yourself, mostly on alts or after closing one of its tabs. It now remembers its tabs per character and leaves yours alone.
- Fixed: clicking Friends with nobody to whisper yet switched the chat box to Say. It now leaves the box as it was and tells you.
- Fixed: loot from a mob killed right after gathering could show in Professions.
- Fixed: an unread number could stay on a tab that had been turned off.
- "Sold" floating text now says "listed at 7s each", so it's clear that it's your listing price. Settings text corrected: chest loot shows in Professions.
- If an older version already took over one of your tabs: right-click that tab > Settings, and untick the message types you don't want.

## 0.9.1 (2026-12-08)
- Fixed: "A buyer has been found for your auction..." and the other auction house notices still showed in General. The game writes them straight into General without a chat event, so the sorting never saw them. They now go to System. This also covers floating text for them.
- /fchat check now says how the last auction notice arrived (event or direct).

## 0.9.0 (2026-12-08)
- Changed: auction house messages (sold, won, outbid, expired, created) now show in the **System** tab instead of Loot, so Loot stays just drops and gold.
- Floating text: item icons next to looted and sold items, a cleaner fade at the end, and a new default spot just above your character. Drag it anywhere with /fchat move.
- New: /fchat float shows a sample of the floating text so you can see where it appears. /fchat check now says if floating text hit an error.
- ForeverChat is now credited to SpawnFrame (spawnframe.dev): addon list, license and a line at the bottom of the settings page.

## 0.8.1 (2026-12-08)
- Same as 0.8.0, now on **Wago** too (0.8.0's Wago upload used the wrong project).

## 0.8.0 (2026-12-08)
- New: **unread counts** on the Group, Guild and Friends tabs. When messages arrive while you're on another tab, a small number shows on the tab; opening it clears it. Not on General, Loot, Professions or System, where messages never stop, and your own messages don't count. Turn it off under Options > AddOns > ForeverChat.
- New floating text: **quest money** ("+1g 20s  Quest") when a quest you hand in pays money, and **mail money** ("+3g 40s  Mail") when you take money from letters; several letters add up on one line. Each has its own checkbox (both on).

## 0.7.0 (2026-12-07)
- New: **floating text**. Short text floats up and fades near the middle of the screen when you loot ("+38c", "+Frilled Lichen x3") and for auction notices ("Sold: Linen Cloth x2 · 7s each"). The same item looted or sold again quickly adds up on one line.
- Each kind has its own checkbox under Options > AddOns > ForeverChat > Floating text: looted items, looted money, auction sold, won, outbid, expired (all on), and auction posted and cancelled (off). One switch turns it all off.
- "Sold" shows the price you listed the item at, when you posted it with ForeverChat installed (before the auction house cut). The gold itself still arrives by mail.
- Size slider in the settings; type /fchat move to drag it somewhere else.
- Only your own loot and auctions. Vendor gold doesn't float, and the Loot tab lines are unchanged.

## 0.6.1 (2026-12-04)
- Fixed: buying from a vendor gave an error ("attempt to call a nil value", Extras.lua) on newer game clients. The item name on gold lines now uses the game's newer merchant functions, and a gold line can never cause an error: if the item can't be named, the line simply shows without it.

## 0.6.0 (2026-12-04)
- Gold lines now name the item: selling to a vendor shows what you sold ("Vendor: +96c [Linen Cloth] x4"), and buying from a vendor, buying at the auction house and an auction deposit show what it was for. Click the item to see it. Mail lines stay as they were, since a letter can be money alone or many items.

## 0.5.0 (2026-11-25)
- ForeverChat now speaks German, French, Spanish, Portuguese (Brazil) and Russian: tab names, the settings page, gold lines and messages follow your game language. Sorting already worked in every language.
- Tabs created before this keep their current name. To get the translated names, turn a tab off and on again in the settings.

## 0.4.0 (2026-11-16)
- Party, Raid and Instance are now one **Group** tab. You're only ever in one group at a time, and WoW Forever only has room for 9 chat tabs, so this frees slots (ForeverChat now uses 6).
- Updating closes your old Party, Raid and Instance tabs automatically, which makes room for the Professions tab.
- Clicking Group talks in instance chat, raid or party, whichever you're in (Say if you're in none).
- Fixed: turning a tab off now frees its slot right away for tabs that didn't fit, instead of needing /fchat apply.
- The "no free slot" message now names the tabs that couldn't be created.

## 0.3.0 (2026-11-16)
- Clicking a tab now sets where you talk, like typing /p or /g: Party → party, Guild → guild, Raid → raid, Instance → instance chat, Friends → whispers the last friend you talked to. General, Loot, Professions and System use Say.
- If you're not in that kind of group (or haven't talked to a friend yet), it uses Say.
- Only General and ForeverChat's tabs do this, and never during combat. Typing /p, /g etc. still works as normal.
- New setting "Clicking a tab sets where you talk" (on by default).

## 0.2.0 (2026-11-16)
- New **Professions** tab (after Loot): crafting ("You create…" and other players' "X creates…"), skill-ups (moved from System), and what you get from fishing, mining and herbalism.
- Loot is now just drops from mobs and chests, looted gold, currency, vendor/AH gold lines and auction house messages. Nobody else's crafting shows there.
- "Show other players' crafting" is now on by default and puts those lines in Professions. Off hides them.
- Professions tab off: your crafts and gathering go back to Loot, skill-ups to System, other players' crafting to General.
- Gathering is detected from the loot window: fishing loot, or loot from a world object (herb, ore node). Chests are world objects too, so chest loot counts as gathering.

## 0.1.1 (2026-11-16)
- Loot tab no longer shows other players' crafting ("Bob creates Bolt of Linen Cloth."). Only your own crafts go to Loot.
- Other players' crafting lines are hidden by default. New setting "Show other players' crafting" puts them back in General.

## 0.1.0 (2026-11-16)
First version.
- Seven sorted tabs after General: Party, Guild, Friends, Loot, Raid, Instance, System. Each can be turned on or off under Options > AddOns > ForeverChat (or `/fchat`).
- Uses Blizzard's own chat tabs, so fonts, colors, search, copy and other chat or UI addons keep working. General's settings are never changed; lines claimed by an active tab are just hidden there.
- Turning a tab off closes it and its messages show in General again. `/fchat off` turns everything off.
- Friends: whispers from friends-list and Battle.net friends. Friends' say/yell is copied here and also stays in General. Whispers from strangers stay in General.
- Loot: item drops, crafting, looted gold, currency, and auction house sold/won/outbid/expired/created messages (matched with the game's own text, so it works in any language).
- Gold lines: the Loot tab gets a short "Vendor: +1g 20s" style line when gold changes at a vendor, auction house, mailbox, trainer or flight master.
- System: achievements, skill-ups, XP, reputation, errors, AFK/DND, friends coming online, channel notices, other server messages, and text that addons print().
- Commands: `/fchat` (settings), `/fchat apply`, `/fchat reset`, `/fchat on|off`, `/fchat check`.
