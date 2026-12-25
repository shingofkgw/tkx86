# TK-MIDI ver.1

A P program for TKx86. A MIDI player and editor, in text mode.

Put `.mid` files on a USB stick, and TK-MIDI plays them:
up to 16 parts at once, with drums, from the speakers of the PC.
You can watch the song in three ways: as keyboards, as a piano roll, and as a score.
You can also change the notes and the instruments, and keep the song in a drawer.

Everything on the screen is made of characters, the notes of the score too.
And there is no sound library behind it: the piano, the flute and the drums
are all calculated by the program while the song plays.

![TK-MIDI](../../screenshots/tk-midi.png)

![TK-MIDI Roll](../../screenshots/tk-midi-roll.png)

![TK-MIDI Score](../../screenshots/tk-midi-score.png)

## Get it

1. Download [bin/tkx86p.bin](bin/tkx86p.bin), and load it into an empty drawer
   (see "Bring Data in from Windows or Linux" in the [Manual](../../docs/manual.md)).
2. Download the sample song, [Canon in D.mid](song/Canon%20in%20D.mid), or take any `.mid` file you have.
   Put it in the top folder of a USB stick. Keep the name as it is.
3. Plug in the USB stick, turn on the PC, and Run TK-MIDI. Choose **USB memory**, then the song, and press Enter.

The USB stick must be plugged in **before** the PC starts.

TK-MIDI needs a 486 or newer CPU, 2 MB of memory and VGA.
For the full sound it needs HD Audio, which most PCs since about 2005 have.
If TK-MIDI finds no HD Audio, it plays one track on the PC speaker.

## Play

| Key | |
|---|---|
| Enter | play / pause |
| Left / Right | one bar back / forward |
| Shift | back to the start. Once more: to the end, to play in reverse |
| Alt | play in reverse, and back to normal |
| Up / Down | choose a track (in the roll: move up / down an octave) |
| Space | track on / off |
| Ctrl + Left / Right | volume of the track |
| Tab | go to VOLUME, TEMPO and KEY at the bottom right, and back |
| F1 / F2 / F3 | Main / Roll / Score |
| F8 | HD Audio / PC speaker (the speaker plays only the chosen track) |
| F9 / F10 | Load / Save |
| Esc | back. From Main: quit |

When you change KEY, the keyboards, the roll, the score and the names of the chords move with it.

## Edit

Choose a track in Main, press F2 for the roll, and F2 again to edit.
The `+` stands on the white line. Up / Down moves the `+`, and Left / Right moves the song under it.
A note under the `+` turns yellow.

![TK-MIDI Edit](../../screenshots/tk-midi-edit.png)

| Key | |
|---|---|
| Space | select the note (it turns red). Once more: set it |
| Arrows | move the selected note |
| Ctrl + Left / Right | make it shorter / longer |
| Del | delete it |
| Ins (or A) | add a note at the `+` |
| Alt | choose the instrument of the track, from 19 |
| Tab | solo: hear only this track |
| F4 / F5 | undo / redo |
| Enter | play / pause |
| F2 or Esc | back to the roll |

![TK-MIDI Instrument](../../screenshots/tk-midi-instrument.png)

## Load and Save

- **Load** (F9): from a USB stick, or from a drawer.
  TK-MIDI lists up to 80 `.mid` files in the top folder of the stick (FAT16 or FAT32).
- **Save** (F10): into a drawer. TK-MIDI never writes to the USB stick.
  A song from a drawer is saved over itself (it asks first), or into an empty drawer.
- The notes and the instruments are saved. VOLUME, TEMPO and KEY are not: they are only for listening.
- TK-MIDI is for **MIDI files up to about 200 KB**. It packs them to fit into one drawer (64 KB).
  If a song is still too big, the timing and the loudness of the notes are rounded a little.

## Limits

- A file can have up to 256 KB and 30,000 notes. If there are more notes, the end of the song is cut off.
- The 128 instruments of MIDI are played with about 30 different sounds.
- The score shows the notes to the nearest 16th.
- The names of the chords are worked out from the notes, so they are sometimes wrong.

## The sample song

*Canon in D* by Johann Pachelbel (1653-1706), arranged for TK-MIDI by Claude (AI).
The music is in the public domain, and the arrangement is free to use, change and share.

## Credits and license

TK-MIDI was written by Claude (AI). Free to use, change and share. There is no warranty.

## For engineers

- 486, real mode, with 32-bit registers. Loaded to 5000:0000 (CS=DS=ES=SS=5000, SP=0000), ends with INT 20h.
- The table of notes is above 1 MB (unreal mode, FS), 8 bytes a note. Blocks of 4 KB are copied down when they are needed.
- Sound: HD Audio, 48 kHz, 16-bit stereo, straight to the controller and the codec, with no driver and no interrupts.
  A ring of 0.34 s is filled a little ahead, 64 frames at a time. Up to 48 voices, made from 12 waves and noise.
- Text mode 80x25, with custom characters. The score is drawn as dots, cut into cells of 8x16,
  and equal cells share one character. The characters for the next page are made while this page is shown.
- A song in a drawer (P): a small program of 256 bytes that says what it is, `TK-MIDI` and 1 at byte 256,
  then six parts packed with LZ: head, steps in time, keys, velocities, lengths, controls.
  See [src/pack.inc](src/pack.inc).
- The drawers are read and written with the BIOS (INT 13h), as Wa-pro does ([src/hdd.inc](src/hdd.inc)).
  The USB stick is read with the BIOS too ([src/usbmid.inc](src/usbmid.inc)).

Build (in this folder):

```
nasm -w-all -f bin -i src/ src/tkmidi.asm -o bin/tkx86p.bin
```
