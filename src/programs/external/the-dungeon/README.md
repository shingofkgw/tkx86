# THE DUNGEON ver.1

A P program for TKx86. A dungeon game in the spirit of the first computer RPGs.

In 1975, on the PLATO system, there was a game called pedit5 ("The Dungeon").
You went down into a dark dungeon alone, fought monsters, found treasure,
and tried to get out alive. THE DUNGEON brings back that feel.

You see only the room or corridor you are in. To find your way,
you draw your own map on graph paper, as players did back then.
Here the graph paper is in the game: press [M], and the square where you stand
is drawn on it. Squares where you never press [M] stay blank.
You can also write notes on the paper.

The dice are shown as numbers. You see each roll, and what it needed.

## Get it

Download [bin/tkx86p.bin](bin/tkx86p.bin), and load it into an empty drawer
(see "Bring Data in from Windows or Linux" in the [Manual](../../../../docs/manual.md)).

## Play it

1. Run THE DUNGEON. The keys, the monsters and the spells are shown first.
2. Roll up an adventurer, give a name, and go down the ladder.
3. Bring treasure back to the exit alive. Then go down again, stronger.
   At 10000 experience, you retire with honor.

| Key | |
|---|---|
| Arrows | walk |
| M | graph paper (your map). On it, arrows move, N writes a note |
| S | cast a spell |
| B | push on a wall (there may be a secret door) |
| H | the keys again |
| Esc | quit |

When a monster appears: F fight, R run away (only in a corridor), S cast a spell.

If your adventurer dies, the treasure is lost, but the graph paper and the notes stay
for the next adventurer. Nothing is saved to the disk: when you quit, the graph paper is lost.

## Where it comes from

A tribute to pedit5 "The Dungeon" (PLATO, 1975) by Rusty Rutherford.
The code was written from scratch for TKx86. The dungeon map
and the pictures are original, not copied from PLATO.

Fixed on 2026-12-24: the lasting spells now working (LIGHT, ESP, SPEED, SENSE, WARD)
are shown at the top right of the screen. Before, they worked but were not shown.

## For engineers

- 8086 only. Loaded to 5000:0000 (CS=DS=SS=5000), ends with INT 20h.
- Text mode 80x25 (mode 03h). ES = B800 after the start.
- The pictures (the adventurer, doors, monsters, chests) are drawn
  by changing characters of the text font (INT 10h AX=1100h).
  The ROM font is put back when it ends (AX=1104h).
- DAC 0 to 2 are changed to black and two oranges, and put back when it ends.
- The dungeon is 20 x 20 squares: `src/dmap.bin` holds the walls, doors,
  secret doors and the exit, and whether each square is a room or a corridor.

Build:

```
nasm -f bin -i src/ src/dungeon.asm -o bin/tkx86p.bin
```

- `src/dungeon.asm`: the game
- `src/dmap.bin`: the dungeon map
- `src/art/monsters.inc`, `src/art/glyphs.inc`: the pictures

All the code was written by Claude (AI). Free to use, change and share. There is no warranty.
