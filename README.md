# Etiquette

A flat, modern group loot roll addon for **WoW Forever** (interface `16001`).

When loot needs rolling, Etiquette opens a window for each item:

- **Item**: quality-coloured icon border, name, and a "Epic • Two-Handed Sword" subtitle. Hover for the tooltip, shift-click to link it.
- **Need / Greed / Pass** buttons. Greed becomes **Transmog** when the game offers it. A button you can't use is greyed out, and hovering it shows why.
- **Timer bar** with seconds remaining. It turns orange for the last 5 seconds.
- **Party status row**: a portrait, name and role icon for each of the other four party members (your own choice is shown by the highlighted button), plus a badge showing whether they picked Need, Greed or Pass or are still deciding. Roll results show next to the role icon, and the winner gets a gold crown.

### Yield to and Need if anyone needs

**Need** and **Greed** don't roll straight away. Your choice waits until everyone else has rolled **and** a short buffer (4 seconds by default) has passed since your last click. The 3-seconds-left cutoff overrides the buffer, so the roll always goes out in time. Each click on a portrait, Need, Greed or the toggle restarts the buffer, so you always have time to set up your rules, even if the whole party rolled before you looked. While the buffer is the only thing holding your roll, the plan line counts down ("rolling in 3s"). Change the buffer with `/etq buffer <seconds>`.

While your choice waits, you can add two rules:

- **Yield to** (Need or Greed): click party members' portraits to mark them. If any of them choose Need, you Pass instead. Use this to let someone have an upgrade.
- **Need if anyone needs** (Greed or Transmog only): tick the toggle next to the plan line. If anyone else chooses Need, you Need too. The toggle is hidden when you can't roll Need on the item.

**Yield to wins**: if someone you yield to needs, you Pass, even when Need if anyone needs is on and others needed too.

Click a portrait again, or right-click it, to clear its mark. Your marks and the toggle stay when you switch between Need and Greed. Click Need or Greed a second time to cancel your choice, which also clears them. **Pass** always rolls immediately.

A line under the timer shows the plan, for example *"Need · Pass if Tharn or Moki needs"*. When the roll goes out, the line explains why, for example *"Passed - yielded to Tharn"* or *"Needed - Moki needed"*.

When the 3-seconds-left cutoff arrives, Etiquette works from what it knows and always rolls. Anyone who hasn't chosen yet counts as not needing. Your pending Need or Greed goes out unless a rule says otherwise. When a rule rolls Need or Greed on a bind-on-pickup item, Etiquette confirms the "this item will bind" popup for you, so it can't hold up the roll in the last seconds.

Several items stack vertically. Each window stays open after you roll so you can watch the rest of the party, then fades out a few seconds after a winner is announced. In raids larger than five, the portraits are replaced with a count of each choice among the other raid members.

Blizzard's default group loot frames are hidden while Etiquette is loaded.

### Themes

Pick a theme from the dropdown under **Options → AddOns → Etiquette**, or with `/etq theme`:

- **Modern** (default): flat dark windows with Etiquette's own tinted icons.
- **Classic**: a copy of the game's default loot roll window, built from the same artwork and positions as Blizzard's own frame. It has the 277×67 loot toast with a border coloured by item quality, the item icon in its quality frame, the name in the game font, the Need, Pass and Greed (or Transmog) buttons in their 2×2 block, and the thin yellow timer along the bottom. Etiquette's extras sit in a tooltip-style strip attached underneath. Each party member gets one line with a role icon, name, roll and status icon, laid out two per row. The plan line and the seconds left sit at the top of the strip. A marked member's line is tinted in the mark's colour instead of being tagged.

Switching themes restyles open windows straight away.

## Install

Copy this folder into your WoW Forever AddOns directory. The folder must be named `etiquette`:

```
World of Warcraft/_forever_/Interface/AddOns/etiquette/etiquette.toc
```

## Commands

| Command | |
|---|---|
| `/etq test [n]` | Show `n` sample windows (default 3) with a simulated party |
| `/etq unlock` / `/etq lock` | Show a drag handle to move the windows (or use Edit Mode, below) |
| `/etq scale <0.5-2>` | Window scale |
| `/etq grow up` / `down` | Which way new windows stack |
| `/etq buffer <0-15>` | Seconds to mark party members after choosing Need/Greed (default 4) |
| `/etq theme modern` / `classic` | Window style (same as the dropdown in the options panel) |
| `/etq options` | Open Etiquette's options panel |
| `/etq reset` | Reset position and settings |
| `/etq debug` | Print loot chat lines Etiquette couldn't read (for troubleshooting party status) |

`/etiquette` works too.

### Edit Mode

Etiquette shows up in the game's **Edit Mode**. While Edit Mode is open, a blue "Etiquette Loot Rolls" box marks where the first roll window appears. Drag it to move the windows. The position saves as soon as you let go, so Edit Mode's Revert button doesn't undo it. When Edit Mode closes, the box hides again, unless you unlocked it with `/etq unlock`.

## How party status works

The game has no API for seeing what other people rolled. Etiquette reads the `CHAT_MSG_LOOT` lines instead ("Tharn has selected Greed for: …", "Need Roll - 87 for … by Moki", "… won: …"). It builds its match patterns from the client's own `LOOT_ROLL_*` strings, so it works in any locale. When two identical items are up for roll at once, each line goes to the window where that player hasn't decided yet.

Role icons come from the assigned group role (tank or healer); if you have no assigned role, your own spec decides yours. Everyone else shares a single DPS icon.

## Development

```
tools/make_icons.py     regenerates media/*.tga (pure Python, no dependencies)
                        add --preview out.png for a contact sheet
tools/smoke_test.lua    runs the addon against a stubbed WoW API:
                        lua tools/smoke_test.lua
```

The modern theme's artwork is all white glyphs tinted in code. Rounded corners come from a single anti-aliased disc texture (`media/circle.tga`) that is sliced into corners and strips.

## Caveats

- Not yet tested inside the WoW Forever client. The logic is covered by the headless smoke test, but the layout hasn't been checked in-game. The classic theme also relies on the game's built-in texture paths and the Settings API still being where Etiquette expects them.
- WoW Forever is in beta, so its interface number (`16001`) and the Midnight-era addon restrictions may change. Etiquette ignores "secret" values instead of erroring on them.
