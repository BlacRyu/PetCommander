# Pet Commander

RTS-style pet control for World of Warcraft: Forever. Hold a modifier and click the world:

| Under the cursor | Order |
| --- | --- |
| An attackable unit | Pet attacks it (optionally also targets it) |
| A neutral unit, e.g. a critter | Attack, ignore, or move there (your choice; always attack in combat) |
| Anything else (ground, friendlies) | Pet moves to that spot and stays, in one click |

**Double-tap** the chord (second tap within the time window, cursor not moved, modifier held) to make the
pet follow you; a separate follow chord can be set too. Your own character can't be clicked in the world,
so "follow" can't be a click on yourself.

Default order chord: **Ctrl + Right Mouse**. While a chord is bound, that modifier-drag no longer turns the
camera.

> **Status: prototype.** Debug logging is on by default and goes to its own `PetCmd` chat tab.

## Options

**Options → AddOns → Pet Commander**, or `/pcmd`:

Everything grays out while *Enable Pet Commander* is off.

- **Bindings:** click a binding button, then press the chord (modifiers plus a key or mouse button); it is
  confirmed when you release. Esc, or 5 seconds without a press, cancels. Plain left or right click is refused
  (it would take over ordinary clicking). *Double-tap to follow* with its time window, and an optional separate
  *Follow me key* (right-click its button to remove it).
- **Orders:** what clicking a neutral unit does; whether attack orders also target the unit; where the pet
  goes after a fight (back to its last move spot, or back to you: attack orders then start with a follow).
- **Feedback:** pings (Attack on the target, On My Way on the move spot; off, only when not in a group, or
  always), floating order text at the cursor, and an arrow from the pet's nameplate to the click (with a
  checkbox for the game's pet nameplate setting it needs).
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
- Addons can't see where a move order lands, so "move close to me = follow" isn't possible; double-tap or
  use the follow chord.
- In combat the double-tap time window can't be enforced (no clock in secure code): there a double-tap is any
  second tap with the modifier held throughout and the cursor not moved more than a few pixels.
- A follow order can't be sent automatically when combat ends (pet orders need a key press or click); the
  "come back to me" option instead puts a follow in front of every attack order.
