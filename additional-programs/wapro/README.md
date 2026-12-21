# Wa-pro ver.1

A P program for TKx86. A Japanese word processor, in real mode.

In the late 1980s, many Japanese homes had a *wa-pro* (ワープロ): a word processor
made only for writing. You typed on a small, gray-blue LCD screen,
turned the reading into kanji, and printed your letter on paper.

Wa-pro brings back that feel on TKx86. It stays in text mode:
the 8x8 Misaki font is drawn twice as tall, and only the characters
on the screen are put into the font memory of the video card.
You type in romaji, and turn words into kanji the SKK way.

![Wa-pro](../../screenshots/wapro.png)

## Get it

Wa-pro needs two drawers: the program and its dictionary.

1. Download [bin/tkx86p.bin](bin/tkx86p.bin), and load it into an empty drawer. This is Wa-pro.
2. Download [dictionary/tkx86p.bin](dictionary/tkx86p.bin), and load it into another empty drawer. This is the dictionary.

See "Bring Data in from Windows or Linux" in the [Manual](../../docs/manual.md).
Give them any name and note. Wa-pro finds the dictionary in the Cabinets by itself.
The dictionary is Data: if you Run it, it only says what it is.

## Write Japanese

Type in romaji: `nihongo` gives にほんご.

To turn a word into kanji, hold **Shift** on its first letter:

| You type | You get |
|---|---|
| `Kanji` then Space | 漢字 |
| `IKu` (Shift again where the okurigana starts) | 行く |
| `MaTte` | 待って |

- **Space** shows the next candidate. From the 3rd Space, a list of 5 is shown at the bottom.
  Space shows the next 5, and 1 to 5 picks one.
- **Enter** takes the candidate (without a new line). Typing the next letter also takes it.
- **Backspace** or **Esc** goes back to the reading.
- **F4** while typing a reading makes it katakana.

The bottom line says it too: 《漢字変換は[Shift]を押して入力》 (to make kanji, press Shift and type).

## Keys

| Key | |
|---|---|
| F1 | Save |
| F2 | Load |
| F3 | Quit (asks if there are changes not saved) |
| F4 | Hiragana / Katakana |
| F5 / F6 | Previous / next page (F6 on the last page makes a new page) |
| F7 | Print |
| Hankaku/Zenkaku (the ` key on a US keyboard) | English / Japanese |
| Arrows | move the cursor |
| Enter | new line |
| Backspace | delete |

## Save, Print, Load

- **Save** (F1): a new text goes into an empty drawer, with a name (up to 12 letters and numbers).
  A text you loaded is saved over itself.
  It is kept as a T, with the note "Wa-pro Text Data".
- **Print** (F7): the text becomes "paper", in an empty drawer, as a P.
  Run it to read it: one page on one screen, on paper-colored ground.
  Left / Right arrows turn the pages, Esc ends.
  Printed paper cannot be loaded back into Wa-pro.
- **Load** (F2): only Wa-pro texts can be chosen.

The windows for these look like those of the Japanese word processors of that time.

## Limits

- One page is 36 characters x 20 lines. A text can have up to 30 pages.
  A page does not flow into the next: when it is full, Wa-pro says so.
- Only the kanji of JIS level 1 (about 3,000) are in the font.
- The dictionary is small (3,377 words), so some words do not turn into kanji.

That is part of the experience: writing Japanese on a machine of the 1980s.

## Where it comes from

- The look is inspired by Japanese word processors such as Sharp's Shoin (WD-X300). Not affiliated with Sharp.
- The way to turn words into kanji comes from SKK, an input method by Masahiko Sato (1987-).

## Credits and licenses

- **Misaki font** (美咲フォント) by Num Kadoma, [littlelimit.net](https://littlelimit.net/misaki.htm).
  Free to use, copy and share, with or without changes. No warranty.
  Wa-pro uses Misaki Gothic (BDF, 2021-05-05), the non-kanji and JIS level 1 kanji.
- **Dictionary**: made from SKK-JISYO.S of the [SKK dictionary](https://github.com/skk-dev/dict)
  (Copyright (C) 1988-2003 Masahiko Sato, Hironobu Takahashi and others; SKK Development Team).
  It is under the **GNU General Public License, version 2 or later**.
  So [dictionary/tkx86p.bin](dictionary/tkx86p.bin) is under the GPL too.
  Its source is [src/dict/SKK-JISYO.S](src/dict/SKK-JISYO.S) and [src/mkdic.py](src/mkdic.py),
  with the small program at its top, [src/dicstub.asm](src/dicstub.asm).
- Wa-pro itself (all the other files) was written by Claude (AI). Free to use, change and share. There is no warranty.

## For engineers

- 8086 only. Loaded to 5000:0000 (CS=DS=ES=SS=5000, SP=0000), ends with INT 20h.
- Memory: the text at 6000:0000, the dictionary at 2000:0000, work for Save / Print / Load at 3000:0000.
- Text mode 40x25 (mode 01h), switched to 8-dot wide characters, so one character is 16x16 on the screen.
  512-character mode (bit 3 of the attribute picks the set), so the text has 8 colors.
- Letters, numbers and a few marks stay in the font. The Japanese characters on the screen get one of 401 places,
  and their shapes (8 bytes, drawn twice as tall) are copied into the font memory (plane 2).
  On a new page everything starts again. While typing, places are kept until they run out.
- Saved text (T): `WAPRO1`, CR LF, then the text in Shift_JIS. New line = CR LF, between pages = FF (0Ch).
- Printed paper (P): [src/prtview.asm](src/prtview.asm) + `WAPRO-PRT` + number of pages + the shapes used + the text as words.
- Dictionary (P): [src/dicstub.asm](src/dicstub.asm) (256 bytes) + `WAPRO-DIC` + lines of `reading /candidate/candidate/`.
  Wa-pro looks at byte 256 of every P drawer when it starts.
- The drawers are read and written with the BIOS (INT 13h), as the Picture Viewer does ([src/hdd.inc](src/hdd.inc)).

Build (in this folder):

```
nasm -f bin -i src/ src/prtview.asm -o src/prtview.bin
nasm -f bin -i src/ src/wapro.asm -o bin/tkx86p.bin
```

The dictionary:

```
nasm -f bin src/dicstub.asm -o src/dicstub.bin
python3 src/mkdic.py src/dict/SKK-JISYO.S src/WAPRO.DIC
cat src/dicstub.bin src/WAPRO.DIC > dictionary/tkx86p.bin
```

(On Windows: `copy /b src\dicstub.bin + src\WAPRO.DIC dictionary\tkx86p.bin`)

`src/font.bin`, `src/data.inc` and `src/vdata.inc` are made by [src/gen.py](src/gen.py)
from `misaki_gothic.bdf` (from littlelimit.net): `python3 src/gen.py misaki_gothic.bdf src`
