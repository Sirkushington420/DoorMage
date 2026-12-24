<p align="center"><img src="docs/logo.png" width="200" alt="DoorMage logo"></p>

# DoorMage

**Order a mage to your door in WoW Forever.** A city portal, water, food and Arcane Intellect in one order. Mages get one button that guides them through every delivery.

![DoorMage interface](docs/preview.png)

*Preview drawn from the addon's own files, with sample players.*

> **Early version.** Tested in a simulated client, not in the live game yet. Testers are welcome: see [TESTING.md](TESTING.md).

## Install

1. Close the game completely. A /reload does not load new pictures.
2. Press **Code > Download ZIP** on this page and unzip it.
3. Rename the folder `DoorMage-main` to `DoorMage` and put it in `World of Warcraft/_forever_/Interface/AddOns`, so you get `AddOns/DoorMage/DoorMage.toc`.
4. Start the game, tick DoorMage in the AddOns list, log in and type `/door`.

One-click orders need the addon on both sides. Customers and mages must be on the same faction.

## For customers

| What | How |
| --- | --- |
| Order | Pick a portal, water, food, Arcane Intellect. Press Order next to a mage, or Ask every mage |
| Party order | Switch on "For my whole party". Everyone gets the right rank for their level. Warriors and rogues get no water. One person pays |
| My usual | Repeats your last order: same mage if on duty, otherwise asks everyone |
| Portal bus | Press Seat, go to the mage, pay, take the portal together |
| Alert me | Tells you when a mage comes on duty who can do what you picked |
| Follow the mage | The Order tab shows the distance, or your place in the queue |
| Star, Good, Bad | Favourites go to the top, bad ones to the bottom. Only you see your votes |

## For mages

| What | How |
| --- | --- |
| Go on duty | Set your prices in Settings first, in silver. 0 means tips. Then switch duty on in Work, or right click the minimap button |
| Button bar | One button does the next step: Conjure > Invite > Travel > Trade > Buff > Portal > Finish |
| Queue | Keep pressing Take while you deliver. Up to 5 wait, each sees a number and a time |
| Portal bus | Pick a time, then a city. Four seats, one rune. The skip button on the bar leaves early |
| Post in Trade | One advert per click, 60 seconds apart. Hover to read it first |
| Pause | By itself: AFK, inside instances, or after 20 seconds of combat |
| Low stock | Warns below 3 Runes of Portals |

Every cast, trade, payment and chat line is a real click. The addon never accepts a trade or moves gold.

## Commands

| Command | What it does |
| --- | --- |
| `/door` | Open or close the window |
| `/door usual` | Repeat your last order |
| `/door duty` | Go on or off duty (mages) |
| `/door sound` | Alert sound on or off |
| `/door chat` | Read chat requests, on or off (mages) |
| `/door block Name`, `/door unblock Name` | Ignore a player, or stop ignoring |
| `/door test` | Self-test for bug reports |

## Known limits

- Tested in a simulated client only, not in the live game yet.
- Hidden messages don't work inside instances. They are held for two minutes and sent when you are out.
- Orders survive /reload and a relog within ten minutes, not a game crash.
- A full party has no room for the mage: water, food and buffs work, a portal doesn't.
- Trial accounts can't send addon messages.

## Files

| File | Holds |
| --- | --- |
| `Data.lua` | Spell IDs, item IDs, cities, limits, defaults |
| `Core.lua` | Names, baskets, prices, events, saved session, commands |
| `Skin.lua` | The look: colors, font, buttons, switches, lists |
| `Toast.lua` | Alert at the top of the screen, sound |
| `Net.lua` | Finding players, hidden whispers, message format |
| `Parser.lua` | Chat line to request |
| `Orders.lua` | Customer side |
| `Jobs.lua` | Mage side. `NextStep` decides the button |
| `Bar.lua` | The one-button bar |
| `UI.lua` | The window and its tabs |
| `PageOrder.lua`, `PageWork.lua`, `PageSettings.lua` | The three pages |
| `Minimap.lua` | The minimap button |
| `Media/` | Logo, textures, icons, font |
| `dev/` | Simulated client and tests, see [TESTING.md](TESTING.md) |

## Report a bug

Open an issue with a screenshot of `/door test` and the text of any Lua error. `/console scriptErrors 1` shows errors in the game.

## Licence and credits

Copyright (c) 2026 Sirkushington420. All rights reserved, see [LICENSE](LICENSE). Font: Rubik (SIL Open Font License). Icons: Phosphor (MIT License).

DoorMage is a fan-made addon and is not affiliated with Blizzard Entertainment.
