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

Default order chord: **Shift + Left Mouse** (Ctrl clashes with Ctrl+S, which toggles sound, and with
Ctrl+click, which pauses the camera's auto-follow; Shift + right-click is the game's loot modifier on
corpses). Prefer right click, as in most RTS games? Set Shift + Right Mouse in the options. While a chord is
bound, that modifier-drag no longer turns the camera.

> **Status: prototype.** The debug log (off by default) goes to its own `PetCmd` chat tab.

## Options

**Options → AddOns → Pet Commander**, or `/pcmd`:

Everything grays out while *Enable Pet Commander* is off.

- **Bindings:** click a binding button, then press the chord (modifiers plus a key or mouse button); it is
  confirmed when you release. Esc, or 5 seconds without a press, cancels. Plain left or right click is refused
  (it would take over ordinary clicking). Each binding has *Clear* and *Default* buttons. *Double-tap to
  follow* with its time window, and an optional separate *Follow me key*.
- **Orders:** what clicking a neutral unit does; whether attack orders also target the unit; where the pet
  goes after a fight (back to its last move spot, or back to you: attack orders then start with a follow).
- **Feedback:** pings (Attack on the target, On My Way on the move spot; off, only when not in a group, or
  always), floating order text at the cursor, and just below the pet's nameplate a symbol (the ping wheel's icons
  in red / green / blue; the animated ping markers; Warcraft III command icons; the pet bar's own icons; or a
  coloured exclamation mark) and, above the nameplate, optional pet speech ("Yes Sir!", "On my way.",
  and now and then "For the Alliance!" / "For the Horde!" when attacking an enemy player). A checkbox toggles
  the game's pet nameplates, which the overhead feedback needs.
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
- The overhead feedback lives on the pet's nameplate, so it disappears when the nameplate does (the game
  shows nameplates up to `nameplateMaxDistance`, 45 yards here).
- Nothing can connect the pet to the click on screen: nameplate positions are secret, and anything anchored
  to a nameplate may not depend on any other frame. So the overhead feedback sits on the nameplate only.
- Addons can't see where a move order lands, so "move close to me = follow" isn't possible; double-tap or
  use the follow chord.
- In combat the double-tap time window can't be enforced (no clock in secure code): there a double-tap is any
  second tap with the modifier held throughout and the cursor not moved more than a few pixels.
- A follow order can't be sent automatically when combat ends (pet orders need a key press or click); the
  "come back to me" option instead puts a follow in front of every attack order.

## License

MIT (see `LICENSE`). The Warcraft III icons in `textures/` belong to Blizzard Entertainment and are not covered.
