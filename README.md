# ForeverChat

Sorted chat tabs for WoW Forever: Group, Guild, Friends, Loot, Professions and System. Uses the
game's own chat tabs, so fonts, colors, search, copy and other chat addons keep working.

Languages: English, German, French, Spanish, Portuguese (Brazil), Russian.

## Install
Copy the `ForeverChat` folder to `World of Warcraft\_forever_\Interface\AddOns\`.

## Use
Tabs appear the first time you log in. Turn them on or off in **Options > AddOns > ForeverChat**
or with `/fchat`. `/fchat check` shows what the addon found on your client.

## Floating text
Your loot and auction notices can float up on screen. Pick which ones in the settings, and type
`/fchat move` to move them.

## Developing
- Tests mock the game's chat: `pip install lupa`, then `python dev/tests/mock_test.py .` and
  `python dev/tests/migrate_test.py .` and
  `python dev/tests/locale_test.py .` (every string in every language) and
  `python dev/tests/float_test.py .` (floating text), `python dev/tests/unread_test.py .` (unread counts)
  and `python dev/tests/ownership_test.py .` (which tabs are ours, and that no message is lost)
- Releasing: set `## Version:` in ForeverChat.toc, put that version's notes in
  `dev/release-notes.md`, then run the Release workflow with the version (or push a tag `vX.Y.Z`).
  It checks the version, runs the tests and uploads to CurseForge with the BigWigs packager.

## Studio standards
This product follows the SpawnFrame studio standards (brand, design, engineering, product and release lifecycle). There is one copy, kept by SpawnFrame (`claude/design-standard.md` in the SpawnFrame project), so this repository links to it instead of keeping its own.
