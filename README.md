# Pet Commander

RTS-style pet control for World of Warcraft: Forever. Hold a modifier and click the world:

| Under the cursor | Order |
| --- | --- |
| An attackable unit | Pet attacks it (optionally also targets it) |
| A neutral unit, e.g. a critter | Attack, ignore, or move there (your choice; always attack in combat) |
| Anything else (ground, friendlies) | Pet moves to that spot and stays, in one click |

An optional second chord makes the pet follow you. Your own character can't be clicked in the world, so
"follow" needs its own chord.

Default order chord: **Ctrl + Right Mouse**. While a chord is bound, that modifier-drag no longer turns the
camera.

> **Status: prototype.** Debug logging is on by default and goes to its own `PetCmd` chat tab.

## Options

**Options → AddOns → Pet Commander**, or `/pcmd`:

- **Bindings:** click a binding button, then press the chord (modifiers plus a key or mouse button); it is
  confirmed when you release. Esc, or 5 seconds without a press, cancels. Right-click the *Follow me* button to
  remove that chord. Plain left or right click is refused (it would take over ordinary clicking).
- **Orders:** what clicking a neutral unit does; whether attack orders also target the unit.
- **Feedback:** pings (Attack on the target, On My Way on the move spot; off, only when not in a group, or
  always) and floating order text (off, at the cursor, or above the pet when friendly pet nameplates are on).
- **Debugging:** the debug log and where it is shown.

Commands: `/pcmd status`, `/pcmd log [clear]`, `/pcmd confirm gamepad|rebind`.

## Install

Copy the `PetCommander` folder into `World of Warcraft\_forever_\Interface\AddOns\`.

## How move orders are placed

`/petmoveto` only starts a pending order that a click on the world has to confirm, and addons can't
simulate that click. In `gamepad` mode the same macro taps the interact button of Blizzard's Forever
gamepad action bar, whose own code confirms a pending move order. If that button can't be reached, the
addon falls back to `rebind`: the order chord temporarily becomes a normal left click, so the next click
places the order.

## Limitations

- In combat, Blizzard's secure code can only tell "attackable" from "not attackable", so neutral units are
  always attacked then.
- The game allows about 3 pings every 5 seconds. Outside combat Pet Commander leaves out pings that would go
  over that; in combat it can't (secure code has no clock), so fast clicking may show the game's ping-limit
  message.
- Addons can't see where a move order lands, so "move close to me = follow" isn't possible; use the follow
  chord.
