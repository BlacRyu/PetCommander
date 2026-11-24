# Pet Commander

RTS-style pet control for World of Warcraft: Forever. Hold a modifier and click the world:

| Under the cursor | Order |
| --- | --- |
| An attackable unit | Pet attacks it |
| Your own character | Pet follows you (outside combat; in combat it moves to that spot) |
| Anything else (ground, other friendlies) | Pet moves to that spot and stays |

Default chord: **Alt + left click**. While Alt is held, Alt + left-drag no longer turns the camera.

> **Status: prototype.** Move orders and how they are confirmed are still being tested; debug logging
> is on by default.

## Install

Copy the `PetCommander` folder into `World of Warcraft\_forever_\Interface\AddOns\`.

## Commands

`/pcmd` (or `/petcommander`):

| Command | Effect |
| --- | --- |
| `on` / `off` | Enable or disable |
| `key <chord>` | Change the chord, e.g. `ALT-BUTTON1`, `CTRL-BUTTON1`, `SHIFT-BUTTON3`, `BUTTON4` |
| `follow` | Toggle "click yourself = follow" |
| `neutral` | Toggle moving to (instead of attacking) neutral units such as critters |
| `confirm rebind\|clear\|none` | Experimental: how a move order gets placed |
| `debug` / `chat` | Toggle debug logging / its chat echo |
| `log [clear]` | Show the last 20 log lines, or clear the log |
| `status` | Show settings and the current binding |

## Limitations

Blizzard's secure code can only tell "attackable" from "not attackable" in combat, so in combat clicking
yourself moves the pet to that spot, and neutral units are always attacked.
