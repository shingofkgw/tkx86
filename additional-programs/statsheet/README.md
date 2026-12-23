# StatSheet ver.1

A P program for TKx86. A spreadsheet that shows you statistics.

The first spreadsheet for home computers, VisiCalc, came out in 1979.
People bought an Apple II just to use it.
But typing numbers into rows is not the fun part.
The fun part is the moment the numbers turn into a picture.

StatSheet looks like a small Excel, in green on black.
Put in numbers, or open a sample, and press a function key:
a graph and real statistics appear at once.
You do not need to know statistics first. Press the key, and look.

![StatSheet](../../screenshots/statsheet.png)

![StatSheet T-Test](../../screenshots/statsheet-ttest.png)

## Get it

Download [bin/tkx86p.bin](bin/tkx86p.bin), and load it into an empty drawer
(see "Bring Data in from Windows or Linux" in the [Manual](../../docs/manual.md)).

StatSheet needs a 386 or newer CPU with a math coprocessor (FPU), as most PCs from the 1990s on have.

## The sheet

- 7 columns (A to G) and 99 rows. A cell holds up to 10 characters: a number or a word.
- Type into the cell under the cursor. **Enter** puts it in and goes down.
  **Backspace** changes the cell, **Delete** empties it.
- Numbers go to the right, words to the left. There are no formulas.
- If row 1 has words over numbers, row 1 is the title row. StatSheet finds this by itself.
- **Ctrl + Left / Right** makes a column narrower or wider (3 to 10).

The right side shows the column under the cursor: a histogram and a box plot,
then Count, Mean, Median, SD, Min, Max, the quartiles and the outliers (`*`).
For a column of words, it shows how many of each kind there are.
At the bottom, it shows the row under the cursor: Sum, Mean, Min, Max.

## Press a key

| Key | | Needs |
|---|---|---|
| F1 | Correl: a scatter plot, r, and the line that fits best | 2 columns of numbers |
| F2 | T-Test: are two columns really different? | 2 columns of numbers |
| F3 | Chi-Sq: do the groups differ? A cross table | 2 columns of words (up to 4 kinds each) |

A key that cannot be used yet is dim.

1. The bottom line says what to choose, like `Set X axis: Hours`.
   **Left / Right** moves the orange mark to another column. **Enter** takes it.
2. Choose the second column the same way.
3. The result appears. **Tab** swaps the two columns. **Esc** goes back to the sheet.

The big number is **p**: how likely a result like this is by luck alone.
If p is below 0.05, StatSheet says `> Looks real`. If not, `> Could be luck`.
p below 0.001 is shown as `p<0.001`, as statistics papers write it.

T-Test shows two answers at once:
**PAIRED** (the same people measured twice) and **UNPAIRED** (two different groups).
Which one is right depends on where the numbers came from.

## Samples

F10 (Load) lists them under "Sample data":

| Sample | | Try |
|---|---|---|
| Class Scores | the test scores of two classes, and hours of study | F1 on Hours and Score, F2 on ClassA and ClassB |
| Anscombe | four sets with the same mean, the same r, the same line | F1 on x and y1, then y2, y3, and x4 with y4 |
| Sleep Drugs | how many more hours 10 patients slept with two drugs | F2: PAIRED and UNPAIRED do not agree |
| Titanic | 98 people on board: class, survived, sex | F3 on Class and Survived, then Sex |
| Random | Team A and Team B, new random numbers each time | F2, again and again. Sometimes luck "looks real" |

To start a new, empty sheet, run StatSheet again.

## Save and Load

- **Save** (F9): a new sheet goes into an empty drawer, with a name (up to 12 letters and numbers).
  A sheet you loaded from a drawer is saved over itself (it asks first).
  A sample is saved as a new sheet.
  It is kept as a T, with the note "StatSheet Data".
- **Load** (F10): choose a Cabinet with Left / Right, then a drawer, or a sample.
  Only StatSheet sheets can be chosen.

A saved sheet is plain text, so it can be read in the Table of TKx86,
or on Windows after Drawer to USB:

```
STATSHEET1
W 6 6 6 6 6 6 6
Name|ClassA|ClassB
Aoi|72|68
```

Line 2 is the width of the columns. Then one row per line, with `|` between the cells.
That is why `|` cannot be typed into a cell.

## Keys

| Key | |
|---|---|
| Arrows | move the cursor |
| PgUp / PgDn | 21 rows up / down |
| Home / End | column A / column G |
| Tab | move right |
| Enter | put in, and go down |
| Backspace | change the cell |
| Delete | empty the cell |
| Ctrl + Left / Right | column width |
| F1 / F2 / F3 | Correl / T-Test / Chi-Sq |
| F9 | Save |
| F10 | Load |
| Esc | Quit (asks first) |

## Where the samples come from

- **Anscombe**: F. J. Anscombe, "Graphs in Statistical Analysis", *The American Statistician* (1973).
  He made the four sets to show why you should always look at the graph.
- **Sleep Drugs**: A. R. Cushny and A. R. Peebles (1905).
  "Student" (W. S. Gosset) used these numbers in 1908, in the paper that started the t-test.
- **Titanic**: 98 people, in the same proportions as the 2,201 people on board
  (by class, sex and survival, from the British inquiry of 1912).
- **Class Scores** and **Random** are made up.

## Credits and license

StatSheet was written by Claude (AI). Free to use, change and share. There is no warranty.

## For engineers

- 386 + FPU (uses 32-bit registers and the x87). Loaded to 5000:0000 (CS=DS=ES=SS=5000, SP=0000), ends with INT 20h.
  BIOS only (INT 10h, 13h, 16h, 1Ah). Everything fits in the one 64 KB segment.
- Text mode 80x25 (mode 03h), blink off so 16 background colors can be used.
  Some colors of the palette (DAC) are changed: the greens, a gray, and the two oranges of THE DUNGEON.
- Custom characters (INT 10h AX=1100h): the cell line, the top-left corner of the sheet, three sizes of dot for the scatter plot,
  and 7-segment LED parts for the big p (2x3 characters for each digit, made by [src/ledgen.py](src/ledgen.py)).
  LED parts that touch the right edge are put in C0h-DFh, where VGA copies the 8th dot into the 9th.
- Statistics: SD with n-1; quartiles by linear interpolation (as Excel QUARTILE.INC); outliers beyond 1.5 IQR;
  Pearson r and least squares; paired t and Welch's t; chi-square test of independence.
  The p of t is found by numerical integration; the p of chi-square from its closed forms.
- The drawers are read and written with the BIOS (INT 13h), as Wa-pro does ([src/hdd.inc](src/hdd.inc), from Wa-pro).
  A sheet is found by `STATSHEET1` at the start of a T drawer.

Build (in this folder):

```
nasm -f bin -i src/ src/statsheet.asm -o bin/tkx86p.bin
```

`src/led.inc` is made by `python3 src/ledgen.py` (it writes led.inc in the current folder).
