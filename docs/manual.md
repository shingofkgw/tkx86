# TKx86 Manual

## Before you start

### A PC only for TKx86

TKx86 uses the whole PC.
Use an old PC that you do not use any more.

- CPU: 386 or later
- BIOS: Legacy or CSM
- Memory: 32 MB or more
- HDD (SSD): 14 MB or more
- Boot: from a USB memory or a CD

When you install TKx86, everything on the HDD (SSD) will be erased (including the OS, such as Windows). Back up the files you need first.

Later, you can install another OS on this PC again (you need its media).

### Installer

The TKx86 installer comes as an .iso file:
tkx86-full.iso (with all the programs) or tkx86.iso (ver.1, with the first programs only).
They are installed in the same way.
You can make a USB installer or a CD installer from it.

#### USB memory

Write the .iso to a USB memory with Rufus (a free tool for Windows).
All data on the USB memory will be erased. Back up the files you need first.

#### CD

Burn the .iso to a blank CD-R.

#### QEMU

You can also try TKx86 without an old PC: install it in QEMU, a virtual machine for Windows and Linux.

## Install

1. Write the .iso to a USB memory (or a CD).
2. Start the PC from it.
3. Go through the installer.
   On the last screen, choose **I agree and Install**.
4. Take out the USB memory (or the CD), and restart.

## Start using TKx86

The screen has 5 units:

- The 10 **Cabinets** have 100 drawers in all (00-99).
  The drawers hold **Punch Cards** (programs and texts).
- On the **Table**, you type machine code, and run it with the **CardReader**.
- The **Display** shows guides and messages.
- The **LEDs** show the code of the last key pressed,
  a memory address and the data at that address.

The screen always shows the keys you can use.

### Keys

- \[Tab]: move between the Cabinet and the Table
- \[Esc]: cancel

### 1. Cabinet

- \[Esc]: safe to turn off the PC
  This is only for people who are used to Windows.
  You can turn off the PC at any time.

Types of Data:

- Program (P): machine code (Hex)
- Text (T): plain text

### 2. Table

- Hx Mode: for a Program (P)
- Tx Mode: for a Text (T)

In Hx Mode:

- \[F3]: set the Punch Card in the CardReader, to run the Program

### 3. CardReader

Load the Program, then run it.

- \[Ctrl]+[Break]: stop the Program and go back to TKx86
  (It does not work in some programs.)

#### Shortcut

- \[Ctrl]+[R]: run the selected Program at once
  (on the Cabinet, or the Table in Hx Mode)

### DOS

- \[F10]: switch the Display to DOS mode
- \[Esc]: back to TKx86

Type `help` to see the commands.
Type `basic` to start BASIC.

### BASIC

- Lines: up to 500 (line numbers 1-999)
- Length: up to 24 characters, with the line number
- Variables: a-z (integers, -32768 to 32767)
- Commands: print, input, goto, if ... then, for ... to ... step / next,
  end, run, list, new, cls, edit n, exit, locate, get, wait
- Expressions: + - * / ( ), = <> < > <= >=,
  rnd(n), scr(x,y), "x" (the code of the character x)
- Errors: Syntax error, Fatal error, Break
- Screen: 25 x 10 (locate x,y: x = 1-25, y = 1-10)
- Editing: type the line again, or `edit n` to bring line n back to the input line.
  (You cannot move the cursor up to a line on the screen.)

#### Shortcut

- \[Ctrl]+[B]: start BASIC at once

## Advanced

### 1. Other Data types

- Internal Program (I): runs in the TKx86 Display
- BASIC Program (B): BASIC code as text

To make an I, use the DOS command `chtype`.
It changes P to I, or I to P.

### 2. BASIC programs

You can save a BASIC program as B Data with `csave`.
First, open a T (or a B) on the Table.
Its text will be overwritten, and it becomes a B.

The DOS command `chtype` also changes a T into a B.

To load a B into BASIC:

1. Open the B on the Table.
2. Press [F4] to set its Punch Card in the CardReader.
3. Go into BASIC, and type `cload`.
   The program now in BASIC is erased first.

## Bring Data in from Windows or Linux

You can bring Data from Windows or Linux into TKx86 with a USB memory
(FAT16 or FAT32).
You can use the installer USB memory. Format it first (FAT32).
Or change the BIOS setting so that the PC does not start from USB.

Put the file directly on the USB memory (not in a folder).
Use one of these file names:

- tkx86p.txt: P as hex text
- tkx86p.bin: P as binary
- tkx86t.txt: T as text

Put the USB memory into the PC before you turn it on.

1. Choose an empty drawer, and press [Enter].
2. Press [F8] to read the USB memory.
3. Type the Name and a Note, then press [F1] (Make this Data).

## Sample Programs

Sample programs are in Cabinets 0-3.
In TKx86 Full, games are in Cabinet 1, and tools are in Cabinet 4.
Choose a drawer and see its Note.
