# PINBALL ver.1

A P program for TKx86. A pinball table made only of characters.

Around 1980, people played pinball on computers whose screens
showed only characters, often in green. The ball was a character, too,
and it jumped from one square to the next.
PINBALL brings back that feel.

There is no gravity here. When the ball hits something, it bounces off
in a random direction. But if you raise a flipper just as the ball
comes down to it, the ball always goes back up.

## Get it

Download [bin/tkx86p.bin](bin/tkx86p.bin), and load it into an empty drawer
(see "Bring Data in from Windows or Linux" in the [Manual](../../../../docs/manual.md)).

## Play it

Run PINBALL, and press [Space] to shoot the ball. You have three balls.

| Key | |
|---|---|
| Space | shoot the ball, play again |
| Z or Left arrow | left flipper |
| / or Right arrow | right flipper |
| Esc | quit |

| On the table | |
|---|---|
| T K X 8 6 | 200 for each letter. Light all five: 5000 more |
| Round bumpers | 100 |
| Slopes above the flippers | 10 |
| ■ | 500, and it disappears. Clear the three on one side: 3000 more |
| ♦ | 1000 |
| ▲ | kicks the ball back up, once. It comes back with the next ball, or when you clear the three ■ on its side |

The high score is not saved to the disk: when you quit, it is lost.

## Where it comes from

Inspired by *Pinball* for the Commodore PET (1980), credited on its title screen
to "AAT - DON Productions" (Vlaardingen, the Netherlands).
The code and the table layout are original to this version.
Not affiliated with the original authors.

## For engineers

- 8086 only. Loaded to 5000:0000 (CS=DS=ES=SS=5000, SP=0000), ends with INT 20h.
- Text mode 40x25 (mode 01h), written straight to B800.
- 11 characters of the text font (the ball, bumpers, slopes) are changed,
  and DAC 2 is changed to a phosphor green. Both go back when it ends (mode 03h).
- INT 9 (keyboard) and the PIT are used directly, and put back when it ends.
- The table is a map of characters. The character that the ball hits decides the score.
- The speed of the ball (`STEP_TICKS`) and the timing of the flippers (`HIT_TICKS`)
  are at the top of the source.

Build:

```
nasm -f bin src/pinball.asm -o bin/tkx86p.bin
```

All the code was written by Claude (AI). Free to use, change and share. There is no warranty.
