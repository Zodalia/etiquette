# Etiquette

A flat, modern group loot roll addon for **WoW Forever** (interface `16001`).

When loot needs rolling, Etiquette opens a window for each item:

- **Item**: quality-coloured icon border, name, and a "Epic • Two-Handed Sword" subtitle. Hover for the tooltip, shift-click to link it.
- **Need / Greed / Pass** buttons. Greed becomes **Transmog** when the game offers it. A button you can't use is greyed out, and hovering it shows why.
- **Timer bar** with seconds remaining. It turns orange for the last 5 seconds.
- **Party status row**: a portrait, name and role icon for each member, plus a badge showing whether they picked Need, Greed or Pass or are still deciding. Roll results show next to the role icon, and the winner gets a gold crown.

Several items stack vertically. Each window stays open after you roll so you can watch the rest of the party, then fades out a few seconds after a winner is announced. In raids of more than 5 people, the portraits are replaced with a count of each choice.

Blizzard's default group loot frames are hidden while Etiquette is loaded.

## Install

Copy this folder into your WoW Forever AddOns directory. The folder must be named `etiquette`:

```
World of Warcraft/_forever_/Interface/AddOns/etiquette/etiquette.toc
```

## Commands

| Command | |
|---|---|
| `/etq test [n]` | Show `n` sample windows (default 3) with a simulated party |
| `/etq unlock` / `/etq lock` | Show a drag handle to move the windows |
| `/etq scale <0.5-2>` | Window scale |
| `/etq grow up` / `down` | Which way new windows stack |
| `/etq reset` | Reset position and settings |

`/etiquette` works too.

## How party status works

The game has no API for seeing what other people rolled. Etiquette reads the `CHAT_MSG_LOOT` lines instead ("Tharn has selected Greed for: …", "Need Roll - 87 for … by Moki", "… won: …"). It builds its match patterns from the client's own `LOOT_ROLL_*` strings, so it works in any locale. When two identical items are up for roll at once, each line goes to the window where that player hasn't decided yet.

Role icons come from the assigned group role (tank or healer). DPS players are split into melee and caster: your own spec decides yours, and other players are guessed from their class.

## Development

```
tools/make_icons.py     regenerates media/*.tga (pure Python, no dependencies)
                        add --preview out.png for a contact sheet
tools/smoke_test.lua    runs the addon against a stubbed WoW API:
                        lua tools/smoke_test.lua
```

All artwork is a white glyph tinted in code. Rounded corners come from a single anti-aliased disc texture (`media/circle.tga`) that is sliced into corners and strips.

## Caveats

- Not yet tested inside the WoW Forever client. The logic is covered by the headless smoke test, but the layout hasn't been checked in-game.
- WoW Forever is in beta, so its interface number (`16001`) and the Midnight-era addon restrictions may change. Etiquette ignores "secret" values instead of erroring on them.
