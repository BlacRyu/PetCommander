# Pet Commander

RTS-style pet control for World of Warcraft: Forever. Hold a modifier and click the world:

| Under the cursor | Order |
| --- | --- |
| An attackable unit | Pet attacks it |
| Anything else (ground, friendlies) | Pet moves to that spot and stays |

An optional second chord (`/pcmd followkey`) makes the pet follow you. Your own character can't be clicked
in the world, so "follow" needs its own chord. To follow by clicking your portrait instead, use Blizzard's
Click Casting (Options → Keybindings → Click Casting) and bind a modifier-click to the pet action *Follow*.

Default chord: **Alt + left click**. While it's bound, Alt + left-drag no longer turns the camera.

> **Status: prototype.** Single-click move orders are still being tested; debug logging is on by default
> and goes to its own `PetCmd` chat tab.

## Install

Copy the `PetCommander` folder into `World of Warcraft\_forever_\Interface\AddOns\`.

## Commands

`/pcmd` (or `/petcommander`):

| Command | Effect |
| --- | --- |
| `on` / `off` | Enable or disable |
| `key <chord>` | Order chord, e.g. `ALT-BUTTON1`, `ALT-BUTTON2` (right click), `CTRL-BUTTON1`, `BUTTON4` |
| `followkey <chord>` / `followkey none` | Chord that makes the pet follow you |
| `neutral` | Toggle moving to (instead of attacking) neutral units such as critters |
| `confirm gamepad\|rebind` | Place move orders with the same click (`gamepad`), or with the next click (`rebind`) |
| `debug` | Toggle debug logging |
| `output tab\|chat\|none` | Where debug lines go; they're always kept in SavedVariables |
| `log [clear]` | Show the last 20 log lines, or clear the log |
| `status` | Show settings and the current binding |

## How move orders are placed

`/petmoveto` only starts a pending order that a click on the world has to confirm, and addons can't
simulate that click. In `gamepad` mode the same macro taps the interact button of Blizzard's Forever
gamepad action bar, whose own code confirms a pending move order. If that button can't be reached, the
addon falls back to `rebind`: the order chord temporarily becomes a normal left click, so the next click
places the order.

## Limitations

In combat, Blizzard's secure code can only tell "attackable" from "not attackable", so neutral units are
always attacked then.
