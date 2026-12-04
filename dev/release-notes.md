## 0.6.1 (2026-12-04)
- Fixed: buying from a vendor gave an error ("attempt to call a nil value", Extras.lua) on newer game clients. The item name on gold lines now uses the game's newer merchant functions, and a gold line can never cause an error: if the item can't be named, the line simply shows without it.
