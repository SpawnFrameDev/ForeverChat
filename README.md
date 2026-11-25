# ForeverChat

Sorted chat tabs for WoW Forever: Group, Guild, Friends, Loot, Professions and System. Uses the
game's own chat tabs, so fonts, colors, search, copy and other chat addons keep working.

Languages: English, German, French, Spanish, Portuguese (Brazil), Russian.

## Install
Copy the `ForeverChat` folder to `World of Warcraft\_forever_\Interface\AddOns\`.

## Use
Tabs appear the first time you log in. Turn them on or off in **Options > AddOns > ForeverChat**
or with `/fchat`. `/fchat check` shows what the addon found on your client.

## Developing
- Tests mock the game's chat: `pip install lupa`, then `python dev/tests/mock_test.py .` and
  `python dev/tests/migrate_test.py .` and
  `python dev/tests/locale_test.py .` (every string in every language)
- Releasing: set `## Version:` in ForeverChat.toc, put that version's notes in
  `dev/release-notes.md`, then run the Release workflow with the version (or push a tag `vX.Y.Z`).
  It checks the version, runs the tests and uploads to CurseForge with the BigWigs packager.
