# FujiBarrage

FujiBarrage is an artillery game for two to ten tanks over FujiNet. Seats with
no player get bots. It runs on the Atari 400/800/XL/XE with 48K, on the Apple
//e and //c with 128K and the Apple IIgs in Super Hi-Res (one disk for all
three), on the Color Computer 1 and 2 with 64K and the
Color Computer 3 (one disk for all three), on the Coleco Adam, on an IBM PC,
XT or PCjr with CGA and 128K or a PC with VGA or MCGA (one disk for both),
on the Heathkit H89 with CP/M or HDOS (its H19 terminal's graphics characters),
on the ZX Spectrum (48K, 128K, +2, +2A or +3) with the FujiNet ZX Spectrum
card (powered by NIRVANA+: 8x2 multicolour, AY music and effects, beeper
effects on a bare 48K), on the Ohio Scientific Challenger 1P (Superboard II)
with the FujiNet card (its 24K of RAM: 32K in all; the 24x24 or the 48x12
screen, CONFIG's; the character ROM's blocks for the field and its tank
characters; the 630 board's colour and tone when there is one), and on the Atari 5200, the Atari 7800 (NTSC or PAL), the Intellivision (NTSC
or PAL), the Bally Astrocade,
the Emerson Arcadia 2001, the Sega Master System (NTSC or PAL; its tunes in
FM on a Japanese one), the NES (NTSC, PAL or a Dendy), the Fairchild
Channel F (NTSC or PAL), the RCA Studio II, the stock ColecoVision and the
Atari 2600 (NTSC or PAL) with the FujiNet cartridge (firmware with its
36-column kernel: fujinet-firmware bddc0aa42 or later, the FujiNet Go 2600
desktop from v0.13.0), and on the Magnavox Odyssey 2 and the Philips Videopac
G7000 with the FujiNet cartridge (in emulation: there is no board yet);
other FujiNet
machines are to follow
(see `docs/PORTING.md`).

The server plays the whole game. A client only shows it: the server sends each
one its field and every shot already worked out at that machine's resolution
and frame rate, so every screen agrees on every hit.

FujiBarrage is an original game in the tradition of the classic artillery
games. Its names, art, music and phrases are its own.

## How to play

Take turns aiming and firing until one tank is left; the last tank standing
wins the round. A round that stalls is a draw the survivors share: ten turns
each with no tank losing energy (every shot on a shield, say), or 25 with no
tank dying. Money comes from damage and kills. Spend it in the shop
between rounds on 33 weapons (missiles, nukes, MIRVs, napalm, rollers, drills,
moles, dirt, lasers) and on items (shields, deflectors, parachutes, fuel,
guidance, batteries, a defence computer).

Bots fill the empty seats, each of a tier: Rookie, Gunner, Ricochet and
Lobber often, Tactician now and then, Sniper and Deadeye seldom, and the
Wildcard (a different one each round). Every bot but a Rookie ranges in: its
first shot at a tank misses wider, and each one after at the same tank
comes closer.

On the Atari:

| | |
|---|---|
| Stick left / right | Angle (hold to go faster) |
| Stick up / down | Power |
| Fire | Shoot |
| SELECT, W or TAB | Next weapon |
| OPTION or I | The items line. The stick picks an item and Fire uses it. Guidance asks for a target (stick, then Fire). Fuel drives the tank with the stick. |
| Return | Done (shop, defence window) |
| Esc | Close the items line; otherwise leave the room |

On the Apple II:

| | |
|---|---|
| Arrows left / right, or the joystick | Angle (hold to go faster) |
| Arrows up / down, or the joystick | Power |
| Space, Open-Apple or Solid-Apple (the joystick's buttons) | Shoot |
| W or TAB | Next weapon |
| I | The items line, as the Atari's: the arrows pick, Space uses |
| Return | Done (shop, defence window) |
| Esc | Close the items line; otherwise leave the room |

On the Apple IIgs the keys are the same, and Esc at the title quits: to the
Finder if the game was started there. Hold H as the disk starts for the
high-res version.

On the Color Computer:

| | |
|---|---|
| Arrows left / right, or the right joystick | Angle (hold to go faster) |
| Arrows up / down, or the right joystick | Power |
| SPACE or the joystick's button | Shoot |
| W (or SHIFT-RIGHT) | Next weapon |
| I | The items line, as the Atari's: the arrows pick, SPACE uses |
| ENTER | Done (shop, defence window) |
| BREAK | Close the items line; otherwise leave the room; on the title and the room list, back to the lobby |
| CLEAR | The colours: the CoCo 1/2's artifact colours the other way round, the CoCo 3's RGB or composite palette |
| SHIFT-CLEAR | Sound off and on |

On the Coleco Adam:

| | |
|---|---|
| Arrows left / right, or the joystick | Angle (hold to go faster) |
| Arrows up / down, or the joystick | Power |
| SPACE or either fire button | Shoot |
| W, TAB, SmartKey II or keypad 0 | Next weapon |
| I, SmartKey I or keypad 1 | The items line, as the Atari's: the arrows pick, SPACE uses |
| RETURN or keypad # | Done (shop, defence window) |
| ESCAPE or keypad * | Close the items line; otherwise leave the room |

On the Sega Master System (control pad 1; Pause is the console's button):

| | |
|---|---|
| Pad left / right | Angle (hold to go faster) |
| Pad up / down | Power |
| Button 1 | Shoot |
| Button 2 (tapped) | Next weapon |
| Button 2 held, then 1 | The items line, as the Atari's: the pad picks, 1 uses |
| Pause | Done (shop, defence window) |
| Button 2 held, then Pause (or an SMS1's Reset) | Close the items line; otherwise leave the room |

On the NES (controller 1):

| | |
|---|---|
| Pad left / right | Angle (hold to go faster) |
| Pad up / down | Power |
| A | Shoot |
| B (tapped) | Next weapon |
| B held, then A | The items line, as the Atari's: the pad picks, A uses |
| START | Done (shop, defence window) |
| SELECT | Close the items line; otherwise leave the room |

On the Fairchild Channel F (the right controller and the console's buttons):

| | |
|---|---|
| Stick left / right | Angle (hold to go faster) |
| Stick up / down | Power |
| Push down | Shoot |
| Twist left / right | The weapon before / after |
| Pull up | The items line, as the Atari's: the stick picks, push uses; pull again shuts it |
| START | Done (shop, defence window) |
| MODE | Leave the room |
| TIME | Sound off and on |

On the ColecoVision (the first controller; the stock console, no Super Game
Module):

| | |
|---|---|
| Stick left / right | Angle (hold to go faster) |
| Stick up / down | Power |
| # | The next weapon |
| FIRE | Shoot |
| * | The items line (then the stick and FIRE) |

On the Atari 2600 (the left joystick and the console's switches):

| | |
|---|---|
| Stick left / right | Angle (hold to go faster) |
| Stick up / down | Power |
| The button | Shoot, when it is let go |
| The button held, then the stick down | The items line: left / right pick an item, the button uses it, down shuts it. Guidance asks for a target (left / right, then the button); fuel drives with left / right until the button. |
| SELECT | The next weapon you own; after the last, ITEMS (the button there opens the items line; using or closing it goes back to the weapon); in the waiting room, the settings |
| RESET | Start over (the name gets the seat back) |

On the RCA Studio II (either keypad):

| | |
|---|---|
| 4 / 6 | Angle (hold to go faster) |
| 2 / 8 | Power |
| 5 | Shoot |
| 1 / 3 | The weapon before / after |
| 7 | The items line, as the Atari's: 4 and 6 pick, 5 uses; 7 again shuts it |
| 9 | Done (shop, defence window); in the waiting room, sound off and on |
| 0 | Leave the room |

On the Odyssey 2 and the Videopac (the left joystick, and the
keyboard):

| | |
|---|---|
| Stick left / right | Angle (hold to go faster) |
| Stick up / down | Power |
| The button | Shoot |
| `W` or ENTER | Your weapons: up / down pick, the button takes it |
| `+` / `-`, SPACE | The next weapon you own, the one before |
| `I` | Your items (guidance then asks for a target; fuel drives with left / right) |
| `S` | The scores; in the waiting room, the settings |
| `?` | Help |
| CLEAR | Back; from the game, leave (it asks: `Y` / `N`) |

On the Atari 5200:

| | |
|---|---|
| Stick left / right | Angle (hold to go faster) |
| Stick up / down | Power |
| Top button | Shoot |
| Lower button | Next weapon |
| # | The items line, as the Atari's: the stick picks, the top button uses |
| START | Done (shop, defence window) |
| * | Close the items line; otherwise leave the room |
| PAUSE | Sound off and on |

On the Atari 7800 (a ProLine joystick in the left port; a 2600 joystick's one
button fires):

| | |
|---|---|
| Stick left / right | Angle (hold to go faster) |
| Stick up / down | Power |
| Left button | Shoot |
| Right button | Next weapon |
| SELECT | The items line, as the Atari's: the stick picks, the left button uses |
| PAUSE | Done (shop, defence window) |
| RESET | Close the items line; otherwise leave the room |

On the Intellivision:

| | |
|---|---|
| Disc left / right | Angle (hold to go faster) |
| Disc up / down | Power |
| Top buttons | Shoot |
| Lower left button | Next weapon |
| Lower right button | The items line, as the Atari's: the disc picks, a top button uses |
| ENTER | Done (shop, defence window) |
| CLEAR | Close the items line; otherwise leave the room |
| 0 | Sound off and on |

On the PC:

| | |
|---|---|
| Left / right (arrows or keypad), joystick | Angle (hold to go faster) |
| Up / down | Power |
| SPACE, the joystick's first button | Shoot |
| TAB, the joystick's second button | Next weapon |
| I | The items line, as the Atari's |
| ENTER | Done (shop, defence window) |
| ESC | Close the items line; otherwise leave the room; on the title, back to the lobby |
| M | Sound off and on |

On the Bally Astrocade:

| | |
|---|---|
| Stick left / right | Angle (hold to go faster) |
| Stick up / down | Power |
| Trigger | Shoot |
| + | Next weapon |
| × | The items line, as the Atari's: the stick picks, the trigger uses |
| = | Done (shop, defence window) |
| C | Close the items line; otherwise leave the room |
| MR | Sound off and on |

On the Emerson Arcadia 2001 (and its clones):

| | |
|---|---|
| Disc left / right | Angle (hold to go faster) |
| Disc up / down | Power |
| FIRE (either side button) | Shoot |
| ENTER | Next weapon; done (shop, defence window) |
| SELECT or keypad 1 | The items line, as the Atari's: the disc picks, FIRE uses |
| CLEAR | Close the items line; otherwise leave the room |
| OPTION | Sound off and on |

On the ZX Spectrum (the keyboard, or a Kempston joystick: the card's port
answers as one):

| | |
|---|---|
| O / P, CAPS SHIFT + 5 / 8, or the joystick | Angle (hold to go faster) |
| Q / A, CAPS SHIFT + 7 / 6, or the joystick | Power |
| SPACE or the joystick's fire | Shoot |
| W | Next weapon |
| I | The items line, as the Atari's: the keys pick, SPACE uses |
| ENTER | Done (shop, defence window) |
| BREAK (CAPS SHIFT + SPACE) or EDIT | Close the items line; otherwise leave the room; on the title, back to CONFIG |

On the Challenger 1P (the keyboard, or joystick 1):

| | |
|---|---|
| O / P, or the joystick | Angle (hold to go faster) |
| Q / A, or the joystick | Power |
| SPACE or the joystick's fire | Shoot |
| W | Next weapon |
| I | The items line, as the Atari's: the keys pick, SPACE uses |
| RETURN | Done (shop, defence window) |
| ESC | Close the items line; otherwise leave the room; on the title, back to CONFIG |

- **Shop:** the stick (disc) moves up and down, Fire (a top button) buys, Left (the lower left button) sells, Return (ENTER) is done.
- **Waiting room:** the host (the first person in) presses Fire to start, and bots fill the empty seats. S (the lower right button) shows the settings and TAB (lower left) turns their pages. The host changes a setting with the stick: up and down pick it, left and right change it.
- **The Intellivision's name:** the disc's up and down pick a letter, right or a top button takes it, left or CLEAR takes one back, the keypad's digits type themselves, and ENTER is done.
- **The Apple II:** the screens are the Atari's, in text; the name is typed, and the left arrow or DELETE takes a letter back.
- **The Color Computer:** the screens are the Atari's: 32 columns in colour on the CoCo 1/2, 40 on the CoCo 3; W (or SHIFT-RIGHT) turns the settings' pages; the name is typed, and LEFT takes a letter back. At power-on the CoCo 1/2 asks whether the screen is blue (which way round its artifact colours are) and the CoCo 3 whether the monitor is RGB or composite; CLEAR changes either later.
- **The 5200:** the screens are the Atari's; 0 shows the waiting room's settings and the lower button turns their pages. With no name from the lobby, the name comes from a wheel: the stick's up and down pick a letter, right or the top button takes it, left takes one back, the keypad's digits type themselves, START is done.
- **The 7800:** the screens are the Atari's, 40 columns in the Namco font, each row its own band; labels yellow, values white, names in their seats' colours. SELECT shows the waiting room's settings and the right button turns their pages. The name (with none from the lobby): the stick's up and down pick a letter, right or the left button takes it, left takes one back, PAUSE is done. RESET on the title goes back to the cartridge's CONFIG. The field has 21 bands of sky and of dirt (the Atari's gradients, finer), each tank in its seat's own colour, fire that cycles, white talk balloons; the title is a field scene.
- **The Adam:** the screens are the Atari's, 32 columns in colour; S (SmartKey III, keypad 2) shows the waiting room's settings and TAB turns their pages; the name is typed, and BACKSPACE takes a letter back.
- **The PC:** the screens are the Atari's, 40 columns in the Namco font: CGA's in its palette 1 on blue, VGA's shaded and the seats in their colours. S shows the waiting room's settings and TAB turns their pages; the name is typed, and BACKSPACE takes a letter back.
- **The Astrocade:** the shop and waiting room are the Atari's, with the trigger for Fire and = for Return; ÷ shows the settings and + turns their pages. The name: the stick's up and down pick a letter, right or the trigger takes it, left, C or CE takes one back, = is done.
- **The Master System:** the screens are the Atari's, 32 columns, each row's letters shaded line by line (a title's run from white to orange, a heading's bar lit from above); labels yellow, values white, names in their seats' colours. The shop: the pad picks, 1 buys, LEFT sells, Pause is done. The waiting room: 2 held with 1 shows the settings and 2 turns their pages; the host changes one with the pad's left and right and starts with 1. The name (with none from the lobby): the pad's up and down pick a letter, right or 1 takes it, left takes one back, Pause is done. On the title, 2 held with Pause goes back to the lobby. The field's surfaces have a crust (grass, snow, sand, by the dirt) over broad strata; the fire's and the explosions' colours cycle; the HUD draws a bar under the name (energy), under POW (power) and under WIND.
- **The NES:** the screens are the Atari's, 32 columns; labels yellow, values white, names in their seats' colours. The shop: the pad picks, A buys, LEFT sells, START is done. The waiting room: B held with A shows the settings and B turns their pages; the host changes one with the pad's left and right and starts with A. The name (with none from the lobby): the pad's up and down pick a letter, A takes it, left takes one back, START is done. (The NES cartridge has no way back to the lobby: turn the console off.) The field's surfaces have a crust over four bands of sky and dirt; the fire's colours cycle; the HUD draws a bar under the name (energy, in its colour), under POW (power) and under WIND.
- **The Channel F:** the screens are 24 columns of a 3x5 font on a light band (the console has a palette a line: one per text row), names in their seats' colours. The shop: the stick picks, push buys, left sells, START is done. The waiting room: HOLD shows the settings and twist turns their pages; the host changes one with the stick's left and right and starts with push. The name (with none from the lobby): the stick's up and down turn the letter, push or right takes it, left or pull takes one back, START is done. The field is 102x46 pixels under two HUD rows, white on black; each line's palette is the sky's (bands of light blue, grey and green; on a night sky black above the hills), the dirt green, the fire red, the tanks blue: yours has a pennant, the one aiming blinks. YOUR TURN! and SET UP DEFENCES flash; talk and hits show on a grey band. A flash and a shake are the field's palettes changing (the picture can't move).
- **The ColecoVision:** the screens are 32 columns of the Namco font. The shop: the stick picks (the list scrolls), FIRE buys, left sells, # is done. The waiting room: 1 shows the settings, 2 turns their pages; the host changes one with the stick's left and right and starts with FIRE. The name (with none from the lobby): up and down turn the letter, FIRE takes it, left takes one back, # is done. The field is 256x168 pixels under three HUD rows (the turn's name, angle and power; energy and weapon; wind and time): sky bands, stars, dirt, fire; the tanks are sprites in their seats' colours, yours with a pennant. YOUR TURN, the defence window, the items line and talk take over the HUD's rows. The sound is the SN76489: the effects, three tunes and the cues.
- **The Studio II:** the screens are 16 columns by 10 rows of the cartridge's text, white on black. The shop: 2 and 8 pick (the list scrolls), 5 buys, 4 sells, 9 is done. The waiting room: 7 shows the settings, 1 and 3 turn their pages, 2 and 8 pick one; the host changes it with 4 and 6 and starts with 5. The name (with none from the lobby): 2 and 8 turn the letter, 5 or 6 takes it, 4 takes one back, 9 is done. The field is 64x108 pixels in one colour under two rows of a small font (the turn's name, angle and power; the weapon, its count and the wind; a bar of energy and of the turn's time): on a day's sky the picture is inverted, black hills under white. Every tank carries its seat's mark (a flag, a ring, a peak and the rest), the same mark beside its name everywhere; the one aiming blinks. YOUR TURN!, the defence window, the items line, talk and hits take over the HUD's rows. The sound is the console's one beep, in rhythms. The title is a field scene.
- **The Atari 2600:** the screens are the cartridge's 36-column kernel (Omegamatrix's 36 Character Kernel, used with his permission): 14 rows of 36, an ink a row, the cursor's row on the cartridge's bar. The waiting room: the seats in their colours (yours on the bar, `*` the host's); SELECT shows the settings (eleven at a time, a row each; the stick picks one, the host changes it with left and right and starts with the button), SELECT again the seats. The shop: up and down pick (DONE first, then what the room's arms level sells, by level, an item a row with its price and bundle; the list scrolls), the button buys a bundle, left sells one; your stock of the pick under the list, your cash and the clock over it. The results: the winner's row lit, each seat's wins. The name (with none from the lobby): a keyboard, the stick over A-Z, 0-9, OK and DEL, the button picks. The firmware needs the 36-column kernel (fujinet-firmware bddc0aa42 or later); on older firmware the first text screen jumps into banks that are not there. The field is 40x80 playfield blocks under three text rows (the turn's name and energy, or YOUR TURN!; the angle, your power and the wind's way; the weapon, or the items line), the sky and the dirt by the round's sky, the tanks in their seats' colours: the shooter's steady, the others shared by the second sprite (tanks on the same rows take turns, every other frame; a tank no sprite can show is a bump of dirt on its spot). The shells are the two missiles, a blast a fireball sprite, a flash the sky; talk ("NAME: phrase") scrolls across the first text row. Tunes and effects on the TIA's two voices.
- **The Odyssey 2:** the screens are seven rows of 16 letters in the console's own font. The shop: up and down pick (the list scrolls), the button or right buys a bundle, left sells one, ENTER is done. The settings: up and down pick, left and right change (the host). The name (with none from the lobby): the keyboard, then ENTER. The field is 160x144, made of the video chip's grid (ten columns, loaded again up to three times on the way down) and its characters; the hills are the server's nearest fit, some 3-5% of the pixels off on open ground and more in a cavern. Every tank is a character in its seat's colour, set on the ground as it is drawn; the shooter's barrel, two shells and the blast are the four sprites. Under it, two rows: whose turn, the angle, the power and the wind; the weapon, talk and hits. The title plays its march on the one voice.
- **The Arcadia:** the screens are 16 columns of the console's own font in two inks (labels cyan, values white). The shop: the disc picks, FIRE buys, LEFT sells, ENTER is done. The waiting room: SELECT (or 1) shows the settings and ENTER turns their pages; the host changes one with the disc's left and right and starts with FIRE. The name: the disc's up and down pick a letter, FIRE or right takes it, left or CLEAR takes one back, ENTER or START is done. The field is 48x48 blocks; up to four tanks are sprites (yours, the shooter's and the next to fire), the rest blocks.
- **The Challenger 1P:** the screens are the Atari's in 24 columns, white on black (a heading in cyan, the chosen row inverted on a 630; '>' marks it without one); on the 48x12 screen the 24x24 text is folded, its rows 12-23 on the right half. S shows the waiting room's settings and W turns their pages; holding a key walks the shop's list at the key repeat's rate. The field is the character ROM's blocks: on the 24x24 screen 48x42 pixels, a character for 2x2 of them (its quadrant blocks; a 3/4 cell is the ROM's triangle), on the 48x12 48x80, a character for a column of 8 (its eighth fills). With a 630, a character has one colour, bright on a dim shade of it: the dirt is drawn exactly in its palette's colour with a dim rim of it, the sky in its bands; the tanks are the ROM's six tank characters, nearest their barrels' angles, in the sky's colour, the turn's inverted (a block, blinking, without colour). A flash is the 630's colour off for a few frames. The title is FUJIBARRAGE in the ROM's blocks over two tanks on the hills. The 630's tone plays the effects and the tunes' melodies; without a 630 the game is silent. Only 32K: the screens between the games and the field take turns in one part of memory, read from the disk (a second or two at the field's start and end).
- **The ZX Spectrum:** the screens are the Atari's, 32 columns of the Namco font, white on blue (labels yellow, values white, names in their seats' colours). S shows the waiting room's settings and W turns their pages; the shop's list scrolls (SPACE buys, left sells, ENTER is done); with no name from the lobby, it is typed. The text screens run with the engine off (every palette they use is one colour, so NIRVANA+'s 2-line bands add nothing): the program has the whole frame, and holding a key walks the shop's list at the key repeat's 15 items a second. The field is 256x168 in NIRVANA+'s 8x2 multicolour (its top row and the HUD's three rows plain): every sky (a gradient, stars, a storm, a sunset, a cavern) and every dirt palette in bands of the Spectrum's fifteen colours, no dither; a block with sky and dirt shows the dirt's hue at the sky's brightness, as a crust. Fire cycles its colours by attribute only; the tanks are drawn into the field in their seats' hues (seats 8-10 share three hues); a flash or a shake is the border. The title is the sunset drawing in two colours a block, "POWERED BY NIRVANA+" on it. Tunes and effects on the AY (any 128K, or a 48K's interface); a bare 48K plays the effects as bursts on the beeper.

The host's settings:

| Page | Settings |
|---|---|
| Field | Sky, bumpiness, slopes, flattened peaks, random land, wind (most, and whether it changes), gravity, air thickness, how much dirt stays up, tanks fall, falls hurt, tunnelling, blast size |
| Walls | The walls (none, wrap, padded, rubber, spring, concrete, random, erratic) and how far the edges extend |
| Game | Tanks (2–10, default 10), rounds (1–100, default 10), play (take turns, all at once, or aim together), turn order and timer, talking tanks and how often, arms level, starting cash, interest, whether bots shop |

The server's six rooms are OPEN RANGE, BOUNCE HOUSE (rubber walls),
WRAPAROUND, MAYHEM (erratic walls and changing wind, all at once), and two
for people only: PEOPLE ONLY (OPEN RANGE's settings) and PEOPLE MAYHEM
(MAYHEM's). Those never have bots: a game needs two people to start, a
person who leaves loses their tank, and a game left with one person ends.

Each round opens with a 30-second defence window if anyone has a defence
computer; its items line opens by itself with the defences only (shields,
parachute, battery, impact fuse). Your turn flashes YOUR TURN!, marks your
tank, and plays its fanfare again after 10 seconds without a press.

## Layout

| Path | What |
|---|---|
| `server/` | `barraged`, the game server (Go), and `refview`, the reference client: it draws what a client of any shape should show, and writes the test scenes' fixtures. |
| `server/internal/` | `sim` the physics and every weapon; `project` each client's view (columns, scripts); `game` the rules and rounds; `bot` the eight bot tiers; `talk` the tanks' phrases; `server` the rooms and links; `view` the reference player. |
| `src/*.c` | The client, platform neutral: menus, rooms, shop, play, the link. |
| `src/platform-specific/*.h` | The API each platform implements. |
| `src/atari/` | The Atari implementation: cc65, ANTIC mode E with compiled DLIs, players and missiles behind the tanks, POKEY, netstream. The script player, the field primitives and the display list compiler are in assembly. |
| `src/6502/` | The script player every 6502 port shares (`ply.s`, `ops.s`, `trk.s`): it draws through the port's own `fld.s`. |
| `src/apple2/` | The Apple II client: cc65, ProDOS. High-res page 1 is the field itself: a colour pixel is two dots, and the game's four values are HGR's four colours in a palette (tank black, sky blue or violet, dirt orange or green, fire white), so `fld.s` draws the field straight into the screen. Mixed mode's four text rows are the HUD; the other screens are 40x24 text. The tanks are black, yours with a pennant, the turn's under a blinking arrow. Sound is a Mockingboard's AY (the Intellivision's effects at this clock), or a few clicks of the speaker. |
| `src/apple2gs/` | The Apple IIgs's: Super Hi-Res drawn by the 65816 in bank 1 (`engine.s`), the shot player's field (`fld.s`), the Ensoniq's sound (`snd.s`), the clock (`gslow.s`). The game, the keys and the link are `src/` and `src/apple2/`'s. |
| `src/intv/` | The Intellivision client, for the FujiNet cartridge. There is no C compiler for the CP1610, so it is `src/*.c` again in IntyBASIC 1.5, with the field, the script player, the GRAM card pool, the tanks and the sound effects in CP1610 assembly. The field is 160x80 in two bit planes in the cartridge's 16-bit RAM; each 8x8 cell that changes gets a GRAM card from a shared pool; the tanks are MOBs (past eight, the extra ones blink). |
| `gfx/intv/` | The Intellivision's cards, drawn as text. |
| `src/coco/` | The Color Computer client, both machines: CMOC and lwtools, the FujiNet over DriveWire (the Disk ROM's, HDB-DOS), the menu and the game as two programs each (`chain.asm`), the timer, the keyboard, the sound's control (`sound.c`: the Apple's Mockingboard driver over three voices) and the tanks and balloons (`field.c`). |
| `src/coco2/` | The CoCo 1/2: PMODE 4's artifact colours are the field's four values (tank black, sky blue, dirt orange, fire white), 128x168 at $1000, drawn by `fld2.asm`; the text, HUD included, is 32 columns of a 3x7 font in colour. Its sound is three voices mixed by the CPU while it would otherwise wait. |
| `src/coco3/` | The CoCo 3: the GIME's 320x200 in 16 colours, the field 320x176 (`fld3.asm`): each value a colour pattern a line (sky gradients by dither, stars, dirt strata), fire cycled through the palette, ten tanks in their seats' colours, RGB and composite palettes; 40-column text in an 8x8 font. Its sound is three voices the GIME timer's IRQ makes. |
| `src/6809/` | The script player both Color Computers share (`ply.asm`, `ops.asm`, `trk.asm`, `pt.asm`: the 6502's, with 16-bit x), drawing through the machine's own `fld*.asm`. |
| `src/atari5200/` | The Atari 5200 client, for the FujiNet cartridge: `src/atari` assembled for the 5200 (its chips' addresses and the graphics in 16K of RAM: `src/atari/hw.inc`, `atari.h`), with the 5200's own start-up (`crt0.s`: the BIOS's vectors, the keypad's interrupt), controller, the cartridge's mailbox as the link (`nstrans.c`) and banks (`bank.s`). A 128K Super Cart: the menu in bank 0, the game in banks 1-3, its core in every bank and the field's, the rooms' and the boot code's overlays in a bank each, called through far wrappers (`tools/atari5200/far.txt`). The catalog is in ROM (16K has no room for it). |
| `src/adam/` | The Coleco Adam client: z88dk (zsdcc and z80asm), EOS. The menu and the game are two programs in one DDP (`chain.asm` loads either from the device it booted from), plus a block of art (the sprites and the font) loaded into the VRAM at start-up. The VDP's interrupt (an NMI) is the clock; the FujiNet is AdamNet DCBs, read without waiting (`nstrans.c`). |
| `src/tms9918/` | The TMS9918A's field, text and title, all assembly, for the Adam now and the ColecoVision and the MSX to come: Graphics II, the field 256x168 kept as two exact bit planes (`fld.asm`) and drawn a changed 8x8 cell at a time (`render.asm`), each line's colours from the round's sky and dirt (solid bands, no dither); the tanks are sprites in their seats' colours, and a tank that would be a fifth on a line is drawn into the cells instead (`field.asm`). |
| `src/z80/` | The script player in Z80 (`ply.asm`, `ops.asm`, `trk.asm`, `pt.asm`: the 6809's), drawing through `src/tms9918/fld.asm`. |
| `src/sound/`, `src/sn76489/` | The Z80 machines' sound: a chip-neutral engine (`snd.asm`: effects, tunes, the shell's whistle, as three voices) and its SN76489 back end (`sn.asm`: the Adam's and the ColecoVision's; the Master System's with `SN_SEGA`). |
| `src/sms/` | The Sega Master System client: z88dk (zsdcc and z80asm), Mode 4. One program in a Sega-mapper image: the code in the fixed 32K, the menus, the rooms and the catalog's code in a ROM bank (FAR, `map.asm`'s trampoline), the title and the tunes in banks of their own. The field's store and the script are in the cartridge's 32K of RAM, the tile cache's tables in its other half. Mode 4 has 448 tiles for 672 field cells, so every cell's picture is a key (its two planes and its lines' colours) and cells alike share a tile (`tcache.asm`, `render.asm`); the text is shaded letters from the same cache (`scr.asm`). The tanks are sprites, eight on a line and two more drawn into the tiles in their colours (`field.asm`); the sparks are sprites too. The tunes are `mus.asm`'s: the PSG's or, with a YM2413, FM. |
| `src/atari7800/` | The Atari 7800 client, for the FujiNet cartridge (SuperGame with 16K of RAM): `src/atari`'s field, shot player and POKEY sound (at the cartridge's $0450) on MARIA. The field is 160A, the Atari's mode E packing, in the cartridge's RAM, 21 zones of 8 lines (`a78.inc`); each zone's display list is two 20-byte halves of the bitmap, and under them a box in each tank's seat colour that shows through the tank's 0 pixels, as the Atari's players do (`fieldm.c`). Each zone's DLI sets its own sky and dirt; the HUD and the text screens are 320A in the Namco font, a row's runs in its inks (`scr.c`, `hud.s`); the frame's DLI flips the lists, keeps the clock and plays the sound (`maria.s`). One program: a 128K SuperGame image, the core in the fixed bank and the 9K every bank shares, the field's, the rooms', the menus', the boot code's, the sound's and the field screen's set-up in a bank each, called through far wrappers (`tools/atari7800/far.txt`, `bank.s`). |
| `src/nes/` | The NES client, for the FujiNet cartridge (MMC3, 32K of CHR-RAM, 8K of WRAM): cc65, one program. The fixed 16K and R7's 8K are always in; the field's, the rooms', the menus', the boot code's and the field screen's set-up overlays take turns in R6 through far wrappers (`tools/nes/far.txt`, `bank.s`). 10K of RAM can't hold a bitmap, so the store keeps each 8x8 field cell as a code (all sky, all dirt, all fire) or as blocks of exact pixels from a shared pool (`fld.s`). Each changed cell is drawn as its own tile in one of seven bands of CHR-RAM that MMC3 IRQs switch down the screen (`render.s`, `crt0.s`). The four palettes are four bands of sky and dirt; the backdrop is the crust on every surface; the HUD's palettes are written in the blank lines over it. The tanks and the sparks are sprites (past eight on a line, the extras blink). The HUD's letters and gauges are `hud.s`'s. The script player is `src/6502`'s with 16-bit x (`FLD_WIDE`). The sound (`snd.s`) is the Z80 machines' engine (`src/sound/snd.asm`: the same effects and tunes) in 6502, on the APU's two pulses, triangle and noise, played from the NMI out of bank 6. PAL and the Dendy are found at start-up (a frame's length): 50 Hz, the HUD's split timed for PAL's shorter lines. |
| `src/msdos/` | The PC client, both builds: Open Watcom, small model, 8086 instructions. The menu and the game are two programs a build, each starting the other by typing its name at DOS's prompt (`plat.c`). The PIT's interrupt (`timer.asm`) is the clock and the speaker; the FujiNet is FUJINET.SYS's serial port driven by the UART's interrupt (FujiBlast's `fbnet.c`, `fbport.c`, `uartisr.asm`), the keyboard INT 9 and the joystick at 201h (`input.c`). The text screens (`scr.c`), the tanks and balloons (`field.c`) and the sound (`sound.c`: the CoCo's three voices on the speaker, the top two by turns) are both builds'. |
| `src/msdos/cga/` | CGA (`BARRAGE.EXE`, `BMENU.EXE`): the screen is the field, 320x176 in mode 4, the value a pixel's colour (`fld.asm`): sky the background, any of 16 a round, dirt, fire and the tanks the palette's three (green, red, brown; their bright set; cyan, magenta, grey or white), set through the BIOS. The tanks are one colour, yours with a pennant. |
| `src/msdos/vga/` | VGA and MCGA (`BARRVGA.EXE`, `BMENUVGA.EXE`): mode 13h, the screen is the field, a byte a pixel (`fld.asm`): each value's colour by its line and x from tables (`video.c`): a sky ramp, stars, dirt strata with a grain, fire bands the DAC cycles; ten tanks in their seats' colours. A round's look is the DAC, set through the BIOS. |
| `src/h89/` | The Heathkit H89 client: z88dk (zsdcc, z80asm), CP/M. The H19 terminal is the screen: `h19.c` keeps what the game drew (`bg`) and what the terminal shows (`have`) and sends the difference as few bytes as it can (cursor moves, `ESC K`, `ESC E`, the terminal's own line insert and delete for the shop's scrolling); `scr.c` is the 80x24 text, `fld.c` the field's store (two bits a block, 160x44) and the script player's primitives (the player is `src/z80`, through `fldglue.asm`), `field.c` composes a changed cell into a character and draws the tanks, barrels and the talk balloon over it. `h89io.asm` is the console and the 2 ms clock, `input.c` the H19's keyboard (the keypad's arrows). |
| `src/8086/` | The script player in 8086 (`ply.asm`, `ops.asm`, `trk.asm`, `pt.asm`: the Z80's), drawing through the build's `fld.asm`. |
| `src/astrocade/` | The Bally Astrocade client, for the FujiNet cartridge: Z80 assembly (zmac), an APPBANK image of 4K pages. The field is the screen's own 160x56 bitmap, as on the Atari; a band interrupt every 4 lines gives each band its sky, two tank colours and the split between them (past two tanks in a band, the extra ones shimmer at 30 Hz). The 4K of screen RAM is all the RAM there is. |
| `src/arcadia/` | The Emerson Arcadia 2001 client, for the FujiNet cartridge: Signetics 2650 assembly (Macroassembler AS), an APPBANK image of 2K pages. The field is the 2637's screen RAM in block graphics: 24 rows of cells of 3x2 blocks, multicolour (sky, dirt, fire), two HUD rows under it; four tanks are sprites, the rest blocks. 84 bytes of console RAM and the cartridge's 1K are all the RAM there is: `tools/arc/checkram.py` keeps the ledger. |
| `src/channelf/` | The Fairchild Channel F client, for the FujiNet cartridge: F8 assembly (Macroassembler AS), an APPBANK image (a fixed 16K and 8K pages). The screen is VRAM written a pixel at a time (about 150 pixels a frame), so the field is kept as a byte a pixel, column by column, in the cartridge's RAM (`disp.inc`, `fld.inc`): the model and the screen's mirror at once, a pixel written only when it changes; columns are written by a kernel that keeps the VRAM's settle time to the clock. Each screen line has its palette: the sky's bands, the HUD's, a message's band, the flash and the shake. The shot player (`p_ply.inc`: `src/6502`'s ops and tracks, blasts as column runs that grow in rings) is copied into cartridge RAM at start-up; the screens are pages of their own; the sound is three tones struck in patterns (`sound.inc`, `tools/chf/mksnd_chf.py`). |
| `src/coleco/` | The ColecoVision client, for the FujiNet cartridge: Z80 assembly (z88dk z80asm), an APPBANK image (a fixed 16K, the font and tables at $E000 and 8K pages). The console has 1K of RAM and a TMS9918 whose VRAM is the only memory to spare, so the field's model is the VRAM picture itself: every run of 8 pixels is written in a form that says what it holds (`vfld.asm`; `tools/coleco/vcodec.py` is its reference), the state (378 bytes) and the shot's script live in VRAM, and the shot player (`src/z80`, with `SCRIPT_VRAM`) copies the op it is running out of VRAM. The text screens are pages of their own (`ui.asm`, `shop.asm`: the catalog, the shop, the results, the settings); `items.asm` is the items line; the sound (`src/sound`, `src/sn76489`) runs from the frame NMI, its tunes' RAM over the shot's tracks. |
| `src/studio2/` | The RCA Studio II client, for the FujiNet cartridge (protocol 2): 1802 assembly (Macroassembler AS) on FujiBlast's Studio II runtime. The console can't write its own picture: the cartridge composes a 64x128 one-bit raster from a background, 16 sprites and 96 images, drawn by operations the console sends (a rectangle, an image, a sprite placed, text). So the field's model is the server's own: the TERRAIN column entries in the cartridge's RAM (`fld.inc`: a first byte a column, a slot of spans), changed only by a G frame or a settle, and the picture is its cache, a column redrawn as a clear and a rectangle a span. The tanks are sprites (each seat's mark over its barrel at the angle and its hull, `tools/s2/mktank_s2.py`), the shells sprites 10-15 (the server's six track slots). The shot player (`p_ply.inc`) is view.go op for op: records in the cartridge's RAM with end frames, blasts as column runs grown in stages. 512 bytes of console RAM hold the hot state (`ram.inc`, page by page); fixed code in every bank image, the boot and rooms list, the waiting room and settings, and the shop and results each a bank at $C400 (`rt/calls.inc`). The sound is the beeper's one tone in rhythms (`sound.inc`, `tools/s2/mksnd_s2.py`). |
| `src/atari2600/` | The Atari 2600 client, for the FujiNet cartridge: 6502 assembly (Macroassembler AS), a 32K image of fifteen 2K banks and the fixed half, one assembly a bank. 128 bytes of RAM, stack included, so the state lives in the cartridge's planes (six of 128 bytes the console reads and only blits write) and its path buffers (the names, the script, the terrain). The field is 40x80 blocks of asymmetric playfield streamed from the planes two lines a row (`kernel.inc`, generated by `tools/a26/mkfield.py`): player 0 is the shooter, player 1 the others, repositioned in seams inside the field with generated RESP1 lines and a late HMOVE; the shells are the missiles. A settle writes its columns a plane at a time through a path buffer and a PATHPOKE (`terrain.asm`), only the rows that change, in slices that fit a frame's spare time. The shot player (`player.asm`) is view.go's, reading the script through a 16-byte plane window. The text screens are the cartridge's 36-column kernel, which the cartridge writes as code from their text and serves as banks of its own: the screens bank jumps in through the fixed tail's `KGO` and gets the frame back at its $17FD; it turns the kernel on as a screen is set up and off before the field, in a blank frame with no transaction out. The banks: boot, field, terrain, the link, the decoder, the text screens, the input and screens' logic, the tanks' jobs, the shot player, the HUD, the shop's rows, the settings, the sound, the name keyboard, the test scenes (`bdefs.inc` keeps the map). |
| `src/o2/` | The Odyssey 2 client, for the FujiNet cartridge: 8048 assembly (Macroassembler AS), 15K: the fixed 1K the interrupts and the display's tables live in (the cartridge's RAM), and seven 2K pages. A terminal: the server sends what the screen shows, ready for the chip (`server/internal/o2term`, `internal/o2`; docs/PROTOCOL.md, "The Odyssey 2's stream"); the client keeps the aiming and a shell's flight. |
| `src/zxspectrum/` | The ZX Spectrum client, for the FujiNet ZX Spectrum card: z88dk (zsdcc and z80asm), one program on a tape at 6000h with the NIRVANA+ ENGINE (by Einar Saukas, from z88dk: `nirvana.asm.m4`, 20 multicolour rows) from DC03h. The card's window at 0000-3FFF holds the rest: the cold code (the menus, the rooms, the catalog, the Z80 player, the field's set-up) in 4K pages of the card's RAM shown at 1000h through a trampoline (`zxboot.asm`, stubs by `tools/zx/mkfar.py`), the field's store (the Adam's layout, `src/tms9918/fld.asm` with `FLD_PAGED`) in three pages shown at 2000h when the mailbox isn't, the title and the sound's data in pages of their own. `render.asm` draws dirty 8x2 blocks into the engine's tables by the look's rules (`tools/zx/mklook_zx.py`: the skies' and dirts' bands, the crust, fire, tanks); `field.asm` the tanks, HUD, balloon and fire; `scr.asm` the text screens; `isr.asm` the frame interrupt with the engine on or off. The sound's chip writes go in the top border, in the time the engine gives its last two sprites (`slot.asm`, `nirvana_cfg.m4`'s `__NIRVANAP_SLOT`): `ay.asm` leaves the AY's registers or a beeper burst for it. |
| `src/osic1p/` | The Challenger 1P client, for the FujiNet card: cc65, a program for each screen (24x24, 48x12) at $1000 with its variables at $0200-$0FFF, and two overlays (`ovl.s`: ROOM, the text screens; FIELD, the field and the 6502 player) taking turns in a window under the C stack, read through the 610 from the disk the program came from (`tools/osi/mkdisk.py` lays them out, `mkovl.py` writes the stubs). `fld.s` is the store (two bit planes, dirt and fire) and draws its changed cells in the ROM's glyphs (`celltab.inc`, from `tools/osi/mklook_osi.py`); `field.c` the tanks, balloon and HUD; `scr.c` the text screens and the title; `nstrans.c` and `nsfast.s` the link on the card's pipe (FujiBlast's; no fujinet-lib: `fuji.c` the appkeys); `snd.s` the 630's tone; `plat.c` the clock (the card's millisecond TICK). |
| `music/` | The tunes, in FujiBlast's text format (`tools/mus.py`). |
| `docs/PROTOCOL.md` | The wire protocol, the state layout and the script ops. |
| `docs/OPS.md` | How every weapon and item reaches the client as script ops. |
| `docs/PORTING.md` | How to bring FujiBarrage to another machine. |
| `tools/` | The font, art and music converters; the Atari rigs (`atarisim/`); the Apple II's (`a2sim/`, `a2rig/`); the Intellivision's (`intvsim/`, `intvrig/`); the Color Computer's (`cocosim/`); the Adam's (`adamsim/`, `adamrig/`); the Master System's (`smssim/`, `sms/`); the NES's (`nessim/`, `nes/`); the 5200's (`a52sim/`, `atari5200/`); the 7800's (`a78sim/`, `atari7800/`); the PC's (`dossim/`, `dosrig/`, `msdos/`, `dos/`); the H89's (`h89sim/`, `h89rig/`, `h89/`); the Channel F's (`chfsim/`, `chfrig/`, `chf/`); the Studio II's (`s2sim/`, `s2rig/`, `s2/`); the ColecoVision's (`colsim/`, `colrig/`, `coleco/`); the 2600's (`a26sim/`, `a26rig/`, `a26/`); the ZX Spectrum's (`zx/`, `zxgo/`; `zxrig/`, MAME, retired); the Challenger 1P's (`osi/`, `osirig/`). |

## Building

```
defoogi make atari      # r2r/atari/barrage.atr
defoogi make apple2     # r2r/apple2/barrage.po
make server             # server/barraged, server/refview
make proto              # src/proto.h (and src/6502/proto.inc, src/6809/proto.inc) from the server's constants
make test               # the server's tests
make intv               # r2r/intv/barrage.rom
make astrocade          # r2r/astrocade/barrage.bin
make arcadia            # r2r/arcadia/barrage.bin
make channelf           # r2r/channelf/barrage.bin
make studio2            # r2r/studio2/barrage.st2
make atari2600          # r2r/atari2600/barrage.bin (and make atari2600-pal)
make o2                 # r2r/o2/barrage.bin
make coco               # r2r/coco/barrage.dsk
make adam               # r2r/adam/barrage.ddp (and barrage.dsk)
make atari5200          # r2r/atari5200/barrage.a52
make atari7800          # r2r/atari7800/barrage.a78
make msdos              # r2r/msdos/barrage.img
make h89-cpm            # r2r/h89-cpm/barrage.h8d (and make h89-boot: a bootable CP/M disk)
make h89-hdos           # r2r/h89-hdos/barrage.h8d
make zxspectrum         # r2r/zxspectrum/barrage.tap
make osic1p             # r2r/osic1p/barrage.65d
```

- **Default server:** `make SERVER=host:port` sets the server the game uses when the lobby gave none. It is remembered.
- **The disk:** single density, picoboot, no DOS. It holds two programs:
  - `BARRAGE.COM` is the game. It boots, reads the FujiNet appkeys (creator 1, app 0x13: the name and the room), and plays.
  - `MENU.COM` is the title, the name entry and the room list. The game loads it from the disk itself when the appkeys don't say who is playing where. The menu saves the keys and reboots into the game. Leaving a room clears the room key and reboots back to the menu.
- **Memory:** the game fills 48K. `src/atari/barrage.cfg` says what goes where, and the link fails when it doesn't fit.
- **The Apple II's disk:** a 140K ProDOS disk holding two programs, as the Atari's: `BARRAGE` (the game) and `MENU` (the title, the name and the rooms), and the IIgs's pair, `BARRGS` and `MENUGS` (`tools/apple2gs/build.mk`: packed with ZX0). A `.SYSTEM` loader each (`tools/a2loader`) picks the pair for the machine; `BARRAGE` and `MENU` are on the disk without the 8K of high-res page 1. `ICONS/BARRAGE.ICONS` is the Finder's icon (`gfx/finder-icon.txt`). Either runs the other by loading its loader (`src/apple2/chain.s`). It needs a 128K //e or //c, or any IIgs (ROM 01 or 03, its own 256K); `/RAM` is unplugged. The clock is a Mockingboard's timer if there is one, else the vertical blank. `src/apple2/barrage.cfg` says what goes where: code below the field, above it to $BDFF, and in the language card. `SERVER=host:port` works as the Atari's.
- **The Astrocade's image:** `r2r/astrocade/barrage.bin`, 52K for the FujiNet cartridge's APPBANK: 8K at $2000 (page 0, then the resident code at $3000), then 4K pages that the code maps at $2000 one at a time. `src/astrocade/build.sh` needs zmac 1.3's source (`~/Workspace/zmac-1.3`, or `ZMACSRC=`) and builds it with a bigger symbol table. It writes the catalog into the image from `barraged -catalog`. Its checks fail a build that overruns a page, the resident code or RAM, or jumps between pages without `FAR`. `SERVER=host:port` works as the Atari's.
- **The Arcadia's image:** `r2r/arcadia/barrage.bin`, 50K for the FujiNet cartridge's APPBANK: page 0's 8K (fixed code at $0000-$05FF and $2000-$28FF, the cartridge's RAM at $0600-$07FF and $2900-$2AFF), then 2K pages that the fixed code maps at $0800 one at a time. `src/arcadia/build.sh` needs Macroassembler AS (`~/asl/asl` and `p2bin`, or `ASL=`/`P2BIN=`) and Go (the catalog, kept in ROM: `barraged -catalog`). Its checks fail a build that overruns a page or the fixed code, nests calls deeper than seven (the 2650's return stack is eight), reads a register a cartridge-RAM write clobbered, branches on a constant's condition code, or overruns a RAM zone or shares a byte between two live overlays (`tools/arc/checkram.py`). `SERVER=host:port` works as the Atari's.
- **The Channel F's image:** `r2r/channelf/barrage.bin`, 64K for the FujiNet cartridge's APPBANK: the fixed 16K at $0800-$47FF, then six 8K pages that the fixed code maps at $4800 one at a time (the title and the rooms; the shot player and the sounds, both copied into the cartridge's RAM at start-up; the field's HUD; the text screens; the test scenes). `src/channelf/build.sh` needs Macroassembler AS (`~/asl/asl` and `p2bin`). The catalog comes from the server at the start of each game, into the cartridge's RAM. Its checks fail a build that overruns the fixed block, a page or RAM (`checksize.py`, the RAM regions laid out by `ram.inc`), calls into another page or across pages without `FAR` (`checkcalls.py`), reads A or the flags after a call that destroyed them (`checkacc.py`), nests calls deeper than the K-stack's 21 (`checkdepth.py`) or defines a label twice (`checkdup.py`: AS's labels are global and case-blind). `SETTLE=` picks the pixel writes' settle time (94 clocks, M.U.L.E.'s; `pal` 105, `bios` 136: no cartridge has measured it yet). `SERVER=host:port` works as the Atari's.
- **The ColecoVision's image:** `r2r/coleco/barrage.col`, for the FujiNet cartridge's APPBANK: the fixed 16K at $8000, the font, tables, effects and tunes at $E000, and the pages at $C000 (the text screens; the shop, results and settings with the catalog). `tools/coleco/build.sh` needs the defoogi toolchain (`tools/z80/z88dk`); `SERVER=host:port` works as the Atari's. `checkram.py` fails a build whose variables meet the stack. `tools/colrig/rig.sh` runs it in MAME against a private server (never fujinet.online).
- **The Studio II's image:** `r2r/studio2/barrage.st2`, an ST2 image for the FujiNet Studio II cartridge (protocol 2): the fixed code and data from $0C00 (the pages the cartridge lets an image claim: never $x000-$x3FF), the cartridge's RAM pages it claims ($A400, $B400, $D400: the catalog and rooms, the field's model, the state and the shot's script and records), and three banks the code selects at $C400 (the boot, the rooms list and the messages; the waiting room, the settings and the title; the shop and the results). About 146 of the 192 blocks an image may claim. `src/studio2/build.sh` needs Macroassembler AS (`~/asl/asl` and `p2bin`) and builds each bank as an assembly of its own (`-D BANK=n`). Its checks fail a build with an opcode the cartridge's DMA can't follow (`checkrom.py`: no 3-cycle opcodes, no IDL, RF read only with LDN, no store through a cartridge pointer), a routine with a short branch across a page (`fitcheck.py`; `fit.sh` sizes every `RFIT`), a value lost to a pointer load (`checkldr.py`), fixed code that differs between the banks (`checkfixed.py`) or a label defined twice (`checkdup.py`); `mkst2.py` writes the image and its claim. `SERVER=host:port` works as the Atari's; `TEST=1` adds the test scenes and a fourth bank for the fixtures.
- **The Atari 2600's image:** `r2r/atari2600/barrage.bin` (`r2r/atari2600-pal/barrage.bin` for PAL), a 32K image for the FujiNet 2600 cartridge: fifteen 2K banks at $1000 and the fixed half, of which only $1F20-$1FFB is code (the bank switch, the transport, the text composing calls). `tools/a26/build.sh` needs Macroassembler AS (`~/asl/asl` and `p2bin`), assembles each bank on its own and checks the mailbox's constants against the cartridge firmware's header (`checkdefs.py`, `~/Workspace/fujinet-firmware`), each bank's end (`checkbanks.py`: p2bin would cut it silently) and that no instruction touches the cartridge's write-only pages but a store (`checkrom.py`). Generated: the field's kernel and its seam lines (`mkfield.py`), the text screens (`mkscr.py`), the catalog's names, the shop's list and the settings (`mkcat.py`, from `barraged -catalog`), the sounds (`mksnd.py`) and the colours (`mkcol.py`: a PAL build maps every hue). `DEFSRV=host:port` (make's `SERVER=`) is the server when the lobby's key names none; `TEST=1` adds bank 14, the offline scenes.
- **The Odyssey 2's image:** `r2r/o2/barrage.bin`, one image for NTSC and PAL consoles (it measures which). `src/o2/build.sh` needs Macroassembler AS (`~/asl/asl` and `p2bin`) and Go: the constants, the shapes and our own screens are written by the server's packages (`server/cmd/o2gen`). It checks each page's end, that a table is read from its own page, the stack's depth (all 8 levels, two of them the interrupts') and the memory (`tools/o2/`).
- **The Color Computer's disk:** `r2r/coco/barrage.dsk`, a Disk BASIC disk for both machines: `BARRAGE.BIN` (`src/coco/launch.asm`) loads the CoCo 3's game on a CoCo 3, else the CoCo 1/2's; the lobby types `RUNM"BARRAGE"` (the disk's name) and `AUTOEXEC.BAS` LOADMs it. Each machine has a game (`BARRAG2`, `BARRAGE3`) and a menu (`BMENU`, `BMENU3`), as the Atari's two programs, and each program is a low core LOADM'd by BASIC and the files its `bank.c` loads after it into all-RAM (the high core at $8000, the art; the CoCo 3's art in a block of its own). The FujiNet boots it over DriveWire (HDB-DOS). `tools/coco/build.mk` needs CMOC 0.1.101, lwtools and toolshed's `decb` (`~/Workspace/toolshed`), and builds fujinet-lib's main branch into `_cache` (`FNLIB`); `src/coco/barrage{,3}.link` say what goes where, and `tools/coco/lwlink-co.py` fails a link that overruns a region. `SERVER=host:port` works as the Atari's.
- **The 5200's cartridge:** `r2r/atari5200/barrage.a52`, a 128K Super Cart (the claim's kind 4) for the FujiNet 5200 cartridge. Bank 0 is the menu (`src/atari5200/menu-a52.cfg`), banks 1-3 the game (`barrage-a52.cfg`); the console starts in bank 3, and each program starts the other as the Atari's two programs do. `tools/atari5200/build.mk` runs cc65 in defoogi; fujinet-lib is fujinet-lib-experimental's add-atari5200 branch (`FNLIB_5200`, default `~/Workspace/fnlib-5200`), built on the host (`tools/atari5200/mkfnlib.sh`). The catalog comes from the server's sources (`barraged -catalog`, `tools/atari5200/mkcat.py`): a server whose catalog has changed says UPDATE FUJIBARRAGE until the image is built again. `tools/atari5200/farcheck.py` fails a build that calls into another bank's overlay without a far wrapper, and `mkrom.py` one that writes into the cartridge's window, reads the mailbox or the bank switch outside their code, or overruns a bank. `SERVER=host:port` works as the Atari's.
- **The 7800's cartridge:** `r2r/atari7800/barrage.a78`, a 128K SuperGame image with the cartridge's 16K of RAM (the claim's kind 5) for the FujiNet 7800 cartridge. One program, as the NES's: the menus are an overlay. `tools/atari7800/build.mk` runs cc65 in defoogi; fujinet-lib is fujinet-lib-experimental's add-atari7800 branch (`FNLIB_7800`, default `~/Workspace/fnlib-7800`), built on the host (`tools/atari7800/mkfnlib.sh`). The catalog is in ROM, as the 5200's. `tools/nes/farcheck.py` fails a build that calls into another bank's overlay without a far wrapper, and `tools/atari7800/mkrom.py` one that stores to the TIA (INPTCTRL), into the bank window outside `bank.s` and the frame's DLI, or read-modify-writes the mailbox; it copies the shared 9K into every bank and writes the header. `SERVER=host:port` works as the Atari's.
- **The Master System's image:** `r2r/sms/barrage.sms`, a 128K Sega-mapper cartridge image for the FujiNet SMS cartridge: banks 0-1 the program, 2 the FAR code, 3 the title picture (`tools/sms/mktitle_sms.py`), 4 and 5 the tunes for the PSG and the YM2413 (`tools/sms/mkmus_sms.py`). `make sms` runs z88dk in the defoogi container at `-SO2` (`tools/sms/build.mk`) and builds its fujinet-lib from `FNLIB_SMS` (fujinet-lib-experimental's add-sms branch); `tools/sms/mkrom.py` writes the "FUJI" claim and the header's checksum, fails a build whose program overruns 7FD8h or whose variables leave the stack under 750 bytes, and checks the cartridge would take it for a Sega mapper. `SERVER=host:port` works as the Atari's.
- **The NES's image:** `r2r/nes/barrage.nes`, an NES 2.0 image for the FujiNet NES cartridge: MMC3, 256K of PRG, 32K of CHR-RAM, 8K of WRAM. `make nes` runs cc65 in the defoogi container (`tools/nes/build.mk`); fujinet-lib is fujinet-lib-experimental's add-nes branch (`FNLIB_NES`, default `~/Workspace/fnlib-nes`), built on the host (`tools/nes/mkfnlib.sh`). The catalog is in ROM, as the 5200's; the sound's data (`tools/mksfx_z80.py --ca65`) in bank 6. `tools/nes/farcheck.py` fails a build that calls into another bank's overlay without a far wrapper, and `checkrom.py` one with no claim at $FFF0, a reset vector outside the fixed banks, a read-modify-write on the mailbox, or a symbol farcheck lets any bank use sitting in an overlay's window. `SERVER=host:port` works as the Atari's.
- **The Adam's image:** `r2r/adam/barrage.ddp`, a 256K tape image (the FujiNet boots it), and the same blocks as `barrage.dsk`, a 160K disk. Block 0 is z88dk's bootstrap; then the game, the menu and the art block. The game boots; the menu, the art and the game again are read with EOS's READ_BLOCK from the device it booted from. `tools/adam/build.mk` runs z88dk in the defoogi container (`tools/z80/z88dk`), at `-SO2` (`-SO3` miscompiles), and builds its fujinet-lib. `tools/adam/mkimage.py` writes the blocks and fails a build whose program overruns C800h (the bootstrap) or whose variables reach the field's store at A700h. `SERVER=host:port` works as the Atari's.
- **The PC's disk:** `r2r/msdos/barrage.img`, a 360K disk with no DOS: the lobby mounts it and runs its `AUTOEXEC.BAT` (the PC's own boot disk, with FUJINET.SYS, stays in charge). `BSEL.COM` types `BARRVGA` on a VGA or MCGA (INT 10h AX=1A00h) and `BARRAGE` on anything else; each build's game (`BARRAGE.EXE`, `BARRVGA.EXE`) and menu (`BMENU.EXE`, `BMENUVGA.EXE`) start each other the same way, and the VGA build on a machine without one hands over to the CGA build's. The CGA build runs on a 4.77 MHz 8088 with 128K, PCjr included (in its CGA mode), the VGA build on an 8 MHz 8086 (a 4.77 MHz XT with an 8-bit VGA runs it, slower). `tools/msdos/build.mk` runs Open Watcom in the defoogi container; fujinet-lib is 5.1.0's msdos release. `tools/msdos/memcheck.py` reports each program's code and data. `SERVER=host:port` works as the Atari's.
- **The H89's disk:** `r2r/h89-cpm/barrage.h8d`, an H17 disk with `BARRAGE.COM` for CP/M 2.2.04 (a 62K or 64K system: the variables and the stack must end under `D806H`, which `tools/h89/h89check.py` checks), and with `make h89-boot` a bootable 64K CP/M disk with it on. It is one program: the menu and the game together (`-DONE_PROGRAM`). The screen is the H19's graphics characters (the terminal in graphics mode, ESC F, 9600 baud): the field is 160x44 blocks, a cell two blocks by two, one character each (quadrants, halves and their reverses, the checkerboard for fire); tanks are a seat's digit in reverse video with a barrel cell by its angle. Nothing but what changed is sent (`src/h89/h19.c`). The link is the H89-ESP32 card's 82C55 (FujiBlast's `fbport.c`, `nstrans.c`, `nsfast.asm`); the one sound is the H19's bell (f1 mutes). `tools/h89/build.mk` runs z88dk in the defoogi container at `-SO2`; fujinet-lib is built with zsdcc (`tools/z80/mkfnlib.sh`, from `FNLIB_H89`, default `~/Workspace/fujinet-lib`). `make h89-hdos` builds `r2r/h89-hdos/barrage.h8d` for HDOS 2.0 (`BARRAGE.ABS`, run from SY1: or the FujiNet's FN0: with FN: loaded): the waiting room, shop, results and menus (`ROOM`) and the field with its script player (`FIELD`) take turns in one window under the program, read from the end of the `.ABS` as they are wanted (`src/h89/ovl.asm`, `tools/h89/hdosovl.py`). `SERVER=host:port` works as the Atari's.
- **The ZX Spectrum's tape:** `r2r/zxspectrum/barrage.tap`, which the card's CONFIG boots on every model: a BASIC loader, the program (6000h up, the NIRVANA+ engine at DC03h) and its eight 4K pages for the card's RAM (D0h-D7h; D8h-DAh are the field's store). `make zxspectrum` runs z88dk in the defoogi container at `-SO2` (`tools/zx/build.mk`, m4 on the host for the engine) and builds its fujinet-lib from `~/Workspace/fujinet-lib` at a pinned commit (`FNLIB_ZX_REV`); `tools/zx/mktap.py` fails a build whose program runs into the engine, whose page passes 4K, or whose buffers in the engine's unused bytes (`NVGAP`) run too far. `make zxspectrum TEST=1` builds the test scenes (`r2r/zxspectrum-test/`), `make zxspectrum STATS=1` the game with counters for `tools/zxgo` (`r2r/zxspectrum-stats/`: at 5E00h, its counters at 5D00h).
- **The Challenger 1P's disk:** `r2r/osic1p/barrage.65d`, which the card's CONFIG boots (its RAM must be on: the boot asks): track 0 (`tools/osi/boot.s`, FujiBlast's) loads the program for the screen CONFIG saved, and each program reads its overlays from the tracks after it. `make osic1p` runs `tools/osi/build.sh` (cc65 on the host, no fujinet-lib): each screen is linked twice, first to learn the overlays' sizes, then with their window under the stack, and `tools/osi/ovlsize.py` fails a resident part that runs into it. `make osic1p TEST=1` builds the test scenes (`r2r/osic1p-test/barrage-test.65d`).
- **The Intellivision's ROM:** `r2r/intv/barrage.rom`, for the FujiNet cartridge, which gives it 7K words of 16-bit RAM at $8000-$9BFF. It needs `as1600` (jzIntv's SDK) on the PATH and IntyBASIC 1.5's source (`IB_SRC`, default `~/Workspace/IntyBASIC`): the Makefile builds the compiler, since 1.4 has no `OPTION MAP`. The ROM is about 24K words of the 26.5K in the windows no other hardware uses; `tools/intv/checkcfg.py` fails a build that strays outside them. `SERVER=host:port` works as the Atari's.

## Running a server

```
server/barraged -stream :9913
```

- **Rooms:** `barraged` serves `room1`–`room4`, plus the hidden `dev1`–`dev3`, whose settings `-devset` (or `BARRAGE_DEVSET`) changes for tests, e.g. `tanks=3,rounds=2,timer=10,tier=0`; `stall=N` makes a dev room's round a draw after N turns each with no tank hurt.
- **Phrases:** `BARRAGE_TALK_FIRE` and `BARRAGE_TALK_LAST` name phrase files of your own: a line each, 40 characters at most.
- **Lobby:** it lists itself in the FujiNet lobby (key 0x13) only when `BARRAGE_LOBBY` is `qa`, `prod` or a URL. `BARRAGE_SERVER_URL` and `BARRAGE_CLIENT_ATARI` (`BARRAGE_CLIENT_INTV`, and so on) then say what it lists.
- **systemd:** `server/barraged.service` is a unit for it.

## Testing

```
cd server && go test ./...
make -C tools/atarisim
make atari TEST=1       # with the offline test scenes (rm -rf build/barrage first)
python3 tools/atarisim/atarisim.py r2r/atari/barrage.atr build/barrage-atari.map SCENARIO OUTDIR
tools/atarisim/refcheck.py OUTDIR WEAPON...
tools/atarisim/rig.sh SCRIPT OUTDIR
tools/atarisim/rig800.sh SECONDS OUTDIR [STICKS]
make apple2 TEST=1      # (rm -rf build/barrage/apple2 first)
python3 tools/a2sim/a2sim.py r2r/apple2/barrage.po build/barrage-apple2.map SCENARIO OUTDIR
tools/a2sim/refcheck.py [-gate] OUTDIR [WEAPON...]
tools/a2rig/rig.sh SCRIPT OUTDIR
make intv TEST=1
python3 tools/intvsim/intvsim.py r2r/intv/barrage.rom SCENARIO OUTDIR
tools/intvsim/refcheck.py OUTDIR WEAPON...
make -C src/intv rig    # build/intv-rig/barrage.rom: its room list the rig's server
tools/intvrig/rig.sh SCENARIO OUTDIR
python3 tools/astrosim/astrosim.py SCENARIO OUTDIR
tools/astrosim/refcheck.py OUTDIR WEAPON...
tools/astrosim/sndwav.py OUTDIR [SOUND...]
make astrocade-rig      # build/astrocade-rig/barrage.bin: its room list the rig's server
tools/astrorig/rig.sh SCENARIO OUTDIR
python3 tools/arcsim/arcsim.py SCENARIO OUTDIR
tools/arc/refcheck.py [-flat] [-shield I] OUTDIR WEAPON...
tools/arc/fieldcheck.py OUTDIR
tools/arc/sndwav.py OUTDIR
make arcadia-rig        # build/arcadia-rig/barrage.bin: its room list the rig's server
tools/arcrig/rig.sh SCENARIO OUTDIR
make coco TEST=1
python3 tools/cocosim/cocosim.py r2r/coco/barrage.dsk build/barrage-game2.map SCENARIO OUTDIR
tools/cocosim/refcheck.py coco2|coco3 [-gate] OUTDIR [WEAPON...]
tools/cocosim/terrcheck.py --fixture OUTDIR
tools/cocosim/rig.sh SCRIPT OUTDIR
tools/cocosim/mixed.sh SCRIPT2 SCRIPT3 OUTDIR
make atari5200 TEST=1
python3 tools/a52sim/a52sim.py r2r/atari5200/barrage.a52 build/a52/game.map SCENARIO OUTDIR
tools/a52sim/refcheck.py [-gate] [-j N] OUTDIR [WEAPON...]
tools/a52sim/rig.sh SCENARIO OUTDIR
make atari7800 TEST=1
python3 tools/a78sim/a78sim.py r2r/atari7800/barrage.a78 build/a78/barrage.map SCENARIO OUTDIR
tools/a78sim/refcheck.py [-gate] [-j N] OUTDIR [WEAPON...]
tools/a78sim/rig.sh SCENARIO OUTDIR
make adam TEST=1
tools/adamsim/adamrun r2r/adam/barrage.ddp build/adam/game.map SCENARIO OUTDIR
tools/adamsim/refcheck.py [-gate] OUTDIR [WEAPON...]
tools/adamsim/terrcheck.py OUTDIR
tools/adamsim/vramcheck.py RAM.bin VRAM.bin
tools/adamrig/rig.sh OUTDIR
make msdos TEST=1
python3 tools/dossim/dossim.py build/msdos/barrage.exe build/msdos/barrage.map SCENARIO OUTDIR
tools/dossim/refcheck.py cga|vga [-gate] [-j N] OUTDIR [WEAPON...]
tools/dossim/terrcheck.py --live cga|vga TAPLOG SCREEN.bin
tools/dosrig/rig.sh SCENARIO OUTDIR
make msdos STATS=1 TEST=1 TEST_SCENE=1 TEST_ARG=2
tools/dosrig/86box.sh FIXDIR SECONDS OUTDIR
make studio2 TEST=1
python3 tools/s2sim/s2sim.py SCENARIO OUTDIR [IMAGE]
tools/s2sim/refcheck.py [-gate] [-flat] [-shield I] OUTDIR [WEAPON...]
tools/s2sim/fieldcheck.py OUTDIR
tools/s2/sndwav_s2.py OUTDIR
make studio2-rig        # build/studio2-rig/barrage.st2: its room list the rig's server
tools/s2rig/rig.sh SCENARIO OUTDIR
TEST=1 OUT=build/a26-test tools/a26/build.sh
tools/a26sim/refcheck.py [-gate] [-flat] [-shield I] OUTDIR [WEAPON...]
tools/a26/sndwav.py OUTDIR
make o2-rig             # build/o2-rig/barrage.bin: the rig's server
tools/o2go/build.sh     # FujiNet Go Odyssey 2 Desktop's core, for the go* gates
tools/o2rig/gates.sh [NAME...]
tools/o2/sndwav.py OUTDIR
make atari2600-rig      # build/a26-rig/barrage.bin: the rig's server, the dev rooms
tools/a26rig/rig.sh OUTDIR SECS
tools/a26sim/stella/live.sh OUTDIR SECS
```

- **`go test`** covers:
  - the physics and every weapon, item and wall;
  - each client shape's columns and scripts, through `refview`'s player, with golden pictures and a fuzzer;
  - the rules, the shop and the rounds;
  - ten-bot games in every mode and with every wall;
  - the bots' tiers.
- **`atarisim.py`** runs the offline test scenes from `src/test.c` in libatari800: the field, a shot, the rooms, the results and the tunes. It takes screenshots, sound and POKEY logs. `PAL=1` makes the Atari a PAL machine.
- **`refcheck.py`** plays one shot per weapon on the Atari and compares its field, pixel for pixel, with `refview`'s.
- **`rig.sh`** plays live in a private network namespace: the server, bots, a copy of fujinet-pc-atari, and asim over NetSIO.
- **`rig800.sh`** does the same with the standalone atari800, whose pacing and interrupt timing are closer to a real machine's.
  - It runs NTSC unless `PAL=1`.
  - It runs atari800 with `-nojoystick`: SDL reads this machine's controllers even headless, and a controller's Y button is atari800's warm start.
- **`a2sim.py`** runs the Apple II's test scenes in MAME's enhanced //e (`MACHINE=apple2c`, `NOMOCK=1` for no Mockingboard): screenshots, memory dumps (`hgrfield.py` decodes high-res page 1 into the field's values), CPU traces (`prof.py`), sound (`A2WAV=`, cut by `sndwav.py`). Scene 7 plays every effect.
- **`tools/a2sim/refcheck.py`** is `refcheck.py` for the Apple II, with each shot's lag; `-gate` runs every weapon on hilly and flat fields and with shields (99 shots), all at 0 pixels.
- **`tools/a2rig/rig.sh`** plays the Apple II live: AppleWin's core (from fujinet-go-apple2-desktop) with its FujiNet on SmartPort, the server and bots in a network namespace; `NOMOCK=1` takes the Mockingboard out. `EXTRA` and `ROOM` put the proxies in the link; `terrcheck.py` holds the field against the server's terrain from `tapproxy.py`'s log. The menu's room list needs a build with `SERVER=127.0.0.1:9913`.
- **`tools/gsrig/`** is the Apple IIgs's: GSplus's core (a private patched copy of `~/Workspace/gsplus`) with the same FujiNet. `rig.sh` plays live (`ROMVER=3`, `EXTRA`, `ROOM`), `finder.sh` starts the game from GS/OS's Finder, `testdisk.sh` makes the `TEST=1` disk for `refcheck.py` (`-gate`: the 99 shots, every pixel's colour number, all at 0) and `scenes.py` (every sound as a WAV); `prof.py` says where the time goes.
- **`intvsim.py`** runs an Intellivision ROM in jzIntv's debugger, a frame at a time: the controller, screenshots and the screen as text, sound, the stack's high water mark and CPU profiles. `PAL=1` makes it a PAL console. The test scenes (`src/intv/test.bas`) are the field, a shot, the rooms, the results, game over, every effect and the tunes.
- **`tools/intvsim/refcheck.py`** is `refcheck.py` for the Intellivision. Every weapon comes out at 0 pixels, on hilly and flat fields and with shields.
- **`astrosim.py`** runs the Astrocade image in MAME's `astrocde` with the FujiNet cartridge, headless: the controls, screenshots and the screen as text, RAM peeks and watches, CPU traces (`traceprof.py`), sound. Its test scenes (`src/astrocade/src/p_test.inc`) are the raster, a sound, and a whole shot from `make fixture-astrocade`.
- **`tools/astrosim/refcheck.py`** is `refcheck.py` for the Astrocade, and also says how many frames each shot runs behind its script. Every weapon comes out at 0 pixels, on hilly and flat fields and with shields.
- **`tools/astrosim/sndwav.py`** writes every effect and tune as a WAV.
- **`tools/astrorig/rig.sh`** plays the Astrocade live, with a copy of fujinet-pc on BoIP; `EXTRA` and `ROOM` put `cutproxy.py`, `dropproxy.py`, `stallproxy.py` (which holds what the client sends, so the server gives up on a shot) or `tapproxy.py` (which logs what the server sends) in the link.
- **`arcsim.py`** runs the Arcadia image in MAME's `arcadia` with the FujiNet cartridge, headless: the controls, screenshots and the screen as text, memory peeks, watches and traces, CPU traces (`traceprof.py`), sound (`ARCSIM_WAV=`). The image is always the test build: its hook (`src/arcadia/src/p_boot.inc`) answers the rig, and the scenes are a shot (3), the screens (4-10: results, game over, the room and settings, the items line, talk, the defence window, the shop), every effect (11) and a tune (12).
- **`tools/arc/refcheck.py`** is `refcheck.py` for the Arcadia's 48x48 blocks: refview's field after each weapon's shot against the screen's 384 cells as `mock_arc.py` draws them, with each shot's lag. Every weapon comes out at 0 cells, on hilly and flat fields and with shields. The slowest shot (MEGA MIRV on a flat field) ends about 1.7 s behind its script. **`fieldcheck.py`** holds a live field against the server's terrain from `tapproxy.py`'s log, and MAME's picture against `arcmodel.py`'s.
- **`tools/arc/sndwav.py`** writes every effect and tune as a WAV, recorded from MAME.
- **`tools/arcrig/rig.sh`** plays the Arcadia live: MAME with a copy of fujinet-pc (the rs232 build: the cartridge's bus over BoIP), the server and bots in a network namespace; `EXTRA` and `ROOM` put `cutproxy.py`, `dropproxy.py`, `garbleproxy.py`, `stallproxy.py` or `tapproxy.py` in the link.
- **`chfsim.py`** runs the Channel F image in MAME's `channelf` with the FujiNet cartridge, headless: the controls (through the image's test hook), screenshots, memory peeks, loads and saves, watches and traces, sound (`CHFSIM_WAV=`). Its **settle guard** is always on: it fails a run that writes a port sooner than the settle time after a pixel's strobe, as a real console would show garbage. `vcheck` holds VRAM against what the game thinks it shows (the field, the text, the palettes). `auto N` plays the game: the host starts, the shop scrolls and buys, our turns aim, change weapons, use the items line and fire, with a watchdog, the screens' text and a VRAM check at every turn. The image is always the test build: its hook (`src/channelf/src/p_boot.inc`) answers only the rig. The scenes (`src/channelf/src/p_test.inc`) are a shot from a fixture (3), the screens over a canned state (4, `tools/chf/mkstate_chf.py`) and every sound (6).
- **`tools/chf/refcheck.py`** is `refcheck.py` for the Channel F: refview's fixture loaded into the running image, the field after the shot against refview's, with each shot's lag. `-gate` runs the 99 shots, all at 0 pixels with VRAM right and the settle guard quiet. The slowest shot (MEGA MIRV on a flat field) ends about 1.8 s behind its script. **`fieldcheck.py`** holds a live field against the server's terrain from `tapproxy.py`'s log.
- **`tools/chf/sndwav.py`** writes every effect and tune as a WAV, recorded from MAME.
- **`tools/chfrig/rig.sh`** plays the Channel F live: MAME with a copy of fujinet-pc (the rs232 build: the cartridge's bus over BoIP), the server and bots in a network namespace; `EXTRA` and `ROOM` put `cutproxy.py`, `dropproxy.py`, `garbleproxy.py`, `stallproxy.py` or `tapproxy.py` in the link.
- **`s2sim.py`** runs the Studio II image in MAME's `studio2` with the FujiNet cartridge (`~/Workspace/mame-studio2`'s `studio2-p2`), headless: the keypads (and CLEAR), screenshots of the raster the cartridge composes, console and cartridge RAM peeks and saves, waits on a byte, traces (`S2SIM_DEBUG=1`, `traceprof.py`), sound (`S2SIM_WAV=`). `short` reports DMA bursts cut short (a 3-cycle opcode: the picture would tear on a console); every gate and live run ends with 0. The image `config` boots the cartridge's own CONFIG instead. The test scenes (`src/studio2/src/p_test.inc`, `test N ARG`) are a shot from a fixture (3), the art (4), the screens over a canned state (5, `tools/s2/mkstate_s2.py`) and every sound (6).
- **`tools/s2sim/refcheck.py`** is `refcheck.py` for the Studio II: refview's fixture patched into a copy of the test image's fixture bank (`tools/s2/mkfix_s2.py`), the model after the shot against refview's field, the raster reported, each shot's lag. `-gate` runs the 99 shots, all at 0 pixels. **`fieldcheck.py`** holds a live model against the server's terrain from `tapproxy.py`'s log, and **`rastercheck.py`** the cartridge's picture (its background raster) against the model.
- **`tools/s2rig/rig.sh`** plays the Studio II live: MAME with a copy of fujinet-pc (the rs232 build: the cartridge's bus over BoIP), the server and bots in a network namespace; `EXTRA` and `ROOM` put the proxies in the link, `CONFIG=1` boots the cartridge's CONFIG with our image on the SD. Scenes in `tools/s2sim/scenes/` (screens, game, long, picture, cut, drop, garble, stall, clear, config).
- **The 2600's:** `tools/a26sim/refcheck.py` builds the test image (bank 14 plays refview's fixture offline: the field loads through the terrain bank, each segment goes through the player as in a room), patches each shot's fixture in and runs MAME unthrottled: the planes against refview's field (`-gate`: the 99 shots, all at 0 pixels), every frame 262 lines, each shot's lag. `tools/a26rig/rig.sh` plays live (MAME's a2600 with the FujiNet cartridge, fujinet-pc over BoIP, the server and bots in a network namespace; `EXTRA`/`ROOM` put a proxy in the link, `MACHINE=a2600p` with a PAL image, `A26_KEYS` presses, `A26_EXTRA` adds a harness). The harnesses in `tools/a26sim/`: `frames.lua` (every frame 262 or 311 lines, no plane store during the picture), `txlint.lua` (no mailbox store while a transaction is out, with `CARTLAG_US`: the real cartridge runs a blit or a row only when a transaction is done, and Stella drops such stores; MAME shows neither), `hw.lua` (both, and `A26_MORE=` more of them), `kcheck.lua` (the picture as MAME drew it against the planes: the playfield's blocks, and no sprite away from a tank), `statewatch.lua` (every change of phase, screen, resync and whole field, with the code that made it: `tools/a26/pcsym.py` names it), `ringdrive.lua` (an item through SELECT's ITEMS stop on each turn), `talkwatch.lua` (each phrase scrolled to its end), `pfdump.lua` with `tools/a26/fieldcheck.py` (the live field against the server's terrain from `tapproxy.py`'s log), `watch.lua`. `RIG_NETEM="delay 30ms 5ms"` puts an internet on the server's port (with `FNPC=~/Workspace/fnpc-nodelay/build/dist` and `CARTLAG_US=8000`), and `tools/rigs/burstproxy.py PORT 9913 t` trickles the stream in pieces of 1-40 bytes so frames split across READs: the 2600's resyncs, its credit and its decoder were only right on localhost before. `TEST=2` builds the jobs fuzz (bank 14 draws ten tanks at random every 16 frames; `run.sh kcheck` checks the pictures). `tools/a26sim/stella/live.sh` plays on the FujiNet Go 2600 desktop's Stella core (`stprobe`). The text screens are the 36-column kernel, whose first columns MAME's TIA draws wrong: judge them in Stella. `tools/a26sim/stella/kprobe.sh OUT tokens` runs `kprobe` (link it as `build.sh` does `stprobe`, against a desktop build with the 36-column kernel) with a private barraged: stick, SELECT and RESET presses, frame pairs (`merge.py OUT` puts each together: the kernel draws half of each glyph a frame), every frame's lines, an autoplay through every screen (`A<secs>`; `SETPLAY=1` walks the settings), and `M<secs>` with `PROF=BANK:ADDR,...` (each a `jsr`: the call's cycles, the vblank's budgets were set from them) or `MARGIN=` (the timer's ticks left at an address). `NAME=none TABLE=none` gives the keyboard and the room list, `NETEM` an internet, `PORT=9914 EXTRA=...cutproxy.py` a lost link.
- **`cocosim.py`** runs the Color Computer's test scenes in MAME, headless: the CoCo 2B by default, `MACHINE=coco3` (or `coco3p`, a PAL one). Screenshots, memory and screen-block dumps (`cocofield.py` decodes the field), CPU traces (`prof.py`), sound (`COCOWAV=`). Scene 7 plays every effect, 6 the tunes.
- **`tools/cocosim/refcheck.py`** is `refcheck.py` for either machine, with each shot's lag; `-gate` runs every weapon on hilly and flat fields and with shields (99 shots), all at 0 pixels on both. The slowest shot (MEGA MIRV on a flat field) ends about 0.8 s behind its script on the CoCo 1/2 and 2.2 s on the CoCo 3.
- **`tools/cocosim/terrcheck.py`** holds the field against its terrain: `--fixture` offline, `--live` against `tapproxy.py`'s log.
- **`tools/cocosim/rig.sh`** plays a Color Computer live: MAME with HDB-DOS on the Becker port, a copy of fujinet-pc (the CoCo build) and the server and bots in a network namespace; `MACHINE=coco3` for the CoCo 3, `EXTRA` and `ROOM` as the Apple's. **`mixed.sh`** puts a CoCo 1/2 and a CoCo 3 in one room (MAME's Becker port can't move from 65504, so the CoCo 3 gets a namespace of its own inside the first).
- **`a52sim.py`** runs the 5200 image in MAME's 5200 with the FujiNet cartridge (`~/Workspace/mame-a5200`), headless: the test scenes, the test hook's input or the real controller (`pad`), screenshots, memory dumps, a store's PC (`wpc`), traces, sound (`A52WAV=`). `shot.sh` and `probe.sh` take a picture or the PC as it boots.
- **`tools/a52sim/refcheck.py`** is `refcheck.py` for the 5200, with each shot's lag; `-gate` runs every weapon on hilly and flat fields and with shields (99 shots), all at 0 pixels. The slowest shot (MEGA MIRV on a flat field) ends about 3.1 s behind its script.
- **`a78sim.py`** runs the 7800 image in MAME's 7800 with the FujiNet cartridge (`~/Workspace/mame-a7800`), headless (`A78SIM_SYSTEM=a7800p` a PAL console): the test scenes, the test hook's input or the real joystick and switches (`pad`), screenshots, memory, traces, sound (`A78WAV=`). Its `dmacheck` walks MARIA's DLL and every zone's display list each frame (the line's DMA against MARIA's 426 cycles, the lists' shape); `auto` plays a whole game (the host starts, the shop scrolls to its end and back and buys, our turns change weapon and fire) with a watchdog. `shot.sh` takes a picture as it boots.
- **`tools/a78sim/refcheck.py`** is `refcheck.py` for the 7800 (the field read across MARIA's zones), with each shot's lag; `-gate` runs the 99 shots, all at 0 pixels. The slowest shot (MEGA MIRV on a flat field) ends about 1.7 s behind its script.
- **`tools/a78sim/rig.sh`** plays the 7800 live: MAME with a copy of fujinet-pc (the rs232 build: the cartridge's bus over BoIP), the server and bots in a network namespace; `EXTRA` and `ROOM` put the proxies in the link, `A78WAV` records the sound.
- **`tools/a52sim/rig.sh`** plays the 5200 live: MAME with a copy of fujinet-pc (the rs232 build: the cartridge's bus over BoIP), the server and bots in a network namespace; `EXTRA` and `ROOM` as the Apple's, `A52WAV` records the sound.
- **`adamrun`** runs the Adam's image in adamcore (FujiNet Go Adam's core, as a library) with no FujiNet, as fast as the host goes: the test scenes, RAM and VRAM dumps, screenshots, sound (`wav`), CPU profiles (`hist`, `prof`), and a shot's segments served from files. Build it with `gcc -O2 -o tools/adamsim/adamrun tools/adamsim/adamrun.c -I$ADAMCORE/include $ADAMCORE/build/libadamcore.a -lm -lpthread`. Scene 7 plays every effect, 6 the tunes, 9 the whistle.
- **`tools/adamsim/refcheck.py`** is `refcheck.py` for the Adam, with each shot's lag; `-gate` runs every weapon on hilly and flat fields and with shields (99 shots), all at 0 pixels. The slowest shot (MEGA MIRV on a flat field) ends about 1.7 s behind its script.
- **`tools/adamsim/terrcheck.py`** holds the field's store against its terrain (`--live` against `tapproxy.py`'s log), and **`vramcheck.py`** holds the screen against the store: every field cell's pattern and colours as `render.asm` should make them. **`firecheck.py`** plays shots frame by frame and counts how much of the store's fire is on the screen.
- **The Challenger 1P's:** on the FujiNet Go OSI desktop's core (`~/Workspace/fujinet-go-osi-desktop`, built in its `build-gnome`; `tools/osirig/mkprobe.py` builds the runner, its headless runner with more steps): `tools/osirig/rig.sh STEPS OUTDIR` boots the disk (`DISK`, default `r2r/osic1p/barrage-rig.65d`: `SERVER=127.0.0.1:9961 tools/osi/build.sh barrage-rig`) through CONFIG against a private barraged in a network namespace (`DEVSET`, `PREFS` for the screen and colour, `PROXY` for a `tools/rigs` proxy) and runs `tools/osirig/scenarios/*.steps` (`title`, `screens`, `field`, `game`, `shopscroll`, `cut`, `drop`, `stall`, `garble`; `sfx` and `tune0-2` record the sound from the TEST disk): `wait`, `key`, `type`, `shot`, `dump`, `peek`, `poke`, `rate` (a counter over time: the frame loop's passes, a hang's watchdog), `waitmem`, `load`, `save`, `recstart`/`recstop` (the sound as a WAV); `@symbol@` is an address from the build's labels. `tools/osirig/refcheck.py [-gate] [-layout 24|48]` plays the 99 shots through the TEST disk's scene 1 (it answers the scene's requests for the fixture and its segments) and compares the store with refview's field, each shot's lag with it. `tools/osi/mklook_osi.py sheet` draws refview's fields in the ROM's glyphs and the 630's colours (the look's study).
- **The ZX Spectrum's:** on the FujiNet Go Spectrum desktop's core (`~/Workspace/fujinet-go-spectrum-desktop`, its `build-tests`; `tools/zxgo/build.sh` builds the probe): `tools/zxgo/zxprobe.sh OUTDIR STEPS` boots `TAP` (default the `STATS=1` tape) through CONFIG against a private barraged in a network namespace (`DEVSET`, `NETEM`, `EXTRA` for a `tools/rigs` proxy) and runs `tools/zxgo/steps/*.steps`: `boot`, `wait`, `key`, `play` (autoplay: the room, the shop, the defence window, our turns), `dumps`, `profile` (every instruction's T-states from the debugger's trace ring, by function, in scripts, between them and on text screens), `peek`, `shot`, `text`; each frame's sample goes to `samples.csv` (`lagreport.py`: each shot's lag, the frames until the screen caught up, cells a frame, where the frames' ends found the program) and every run has the frame guard and the stack's low-water mark. `hudcheck.py` holds the HUD to its cache, `shoprate.py` reads `shopscroll`'s rate, `refcheck.py -gate` plays the 99 shots (`ZX_TAP` for another TEST tape), `decodetest/run.sh [time]` compares the frame decoder with the C it replaced. The MAME rig below is retired: `tools/zxrig/run.sh SCENARIO TAP [--model spectrum|spec128|specpls2|specpl2a|specpls3]` runs MAME with the FujiNet card, a private fujinet-pc and (`; server` in the steps) a private barraged with bots: `tools/zxrig/scenarios/*.steps` (`live`, `game`, `shop`, `shopscroll`, `menus`, `room`, `settings`, `title`, `cut`, `drop`, `stall`, `garble`, `livesnd`, `titlesnd`, `scene`, `engine`) wait for text on the screen, press keys, dump RAM and the store's pages, record sound (`; wav`). Every run has a guard: it fails on a frame whose interrupt didn't run exactly once. `tools/zxrig/refcheck.py -gate` plays the 99 shots offline (the Lua serves the fixture and its segments) and compares the store with refview's field, each shot's lag with it (`ZX_MODEL=spec128` for a 128K; `-trace` traces a shot for `zxprof.py`). `blockcheck.py` checks every block on the screen against the store and the look, `bandcheck.py` the bands' colours; `shoprate.py` reads `shopscroll`'s rate (the shop's list held down, then up: items a second). `tools/zx/enginetest/` checks the engine's picture to the pixel on each model (`ET_SLOT=n` for each of the sound slot's paths).
- **`smsrun`** (`tools/smssim/build.sh`: FujiNet Go SMS's core, compiled from its sources in `~/Workspace/fujinet-go-sms-desktop`) runs the Master System's image with the cartridge's model, as fast as the host goes or (`SMSRUN_THROTTLE=1`) in real time, on any of the core's consoles (`SMSRUN_MODEL`: `sms1`, `sms`, `smspal`, `smsj` with its YM2413): the test scenes, RAM, VRAM and the cartridge's RAM, screenshots, sound, the pad, CPU profiles, a shot's segments served from files. `tools/smssim/refcheck.py` is `refcheck.py` for it, with each shot's lag and `vramcheck.py` on the screen it leaves (every field cell's tile against the store, the crust and the colours included); `-gate` runs the 99 shots, all at 0 pixels and every cell right. The slowest shot (MEGA MIRV on a flat field) ends about 1.8 s behind its script. `firecheck.py` plays shots frame by frame and counts how much of the store's fire is on the screen. `tccheck.py` checks the tile cache's tables in a dump. **`tools/smssim/rig.sh`** plays it live: smsrun in real time with a copy of fujinet-pc (the rs232 build, over BoIP), the server and bots in a network namespace; `EXTRA` and `ROOM` put the proxies in the link.
- **`nesrun`** (`tools/nessim/build.sh`: FujiNet Go NES's core, compiled from its sources in `~/Workspace/fujinet-go-nes-desktop`) runs the NES image with the cartridge's model, as fast as the host goes or (`NESRUN_THROTTLE=1`) in real time, NTSC, PAL or a Dendy (`NESRUN_REGION`): the test scenes, RAM, WRAM and VRAM, screenshots, the pad, a shot's segments served from files, sound (`wav`), the CPU by function (`prof`, named by `prof.py` from the link's debug file), the PPU's register writes with their dots (`events`). Its **PPU guard** (on unless `NESRUN_GUARD=0`) fails any run that writes the PPU while it draws or puts the display back late. `tools/nessim/refcheck.py` is `refcheck.py` for it, with each shot's lag; `-gate` runs the 99 shots, all at 0 pixels. `vramcheck.py` holds the screen a run leaves against the store (every field cell's tile, the crust included), `textcheck.py` a text screen (the shop's list against the catalog), and `firecheck.py` counts how much of the store's fire is on the screen, frame by frame. The slowest shot (MEGA MIRV on a flat field) ends about 2.3 s behind its script; a field shows in about 1.3 s. **`tools/nessim/rig.sh`** plays it live: nesrun in real time with a copy of fujinet-pc (the rs232 build, over BoIP), the server and bots in a network namespace; `EXTRA` and `ROOM` put the proxies in the link.
- **`tools/adamrig/rig.sh`** plays the Adam live: adamcore with a copy of fujinet-pc (the Adam build) over AdamNet, the server and bots in a network namespace. `KEYS` types at given seconds, `WAV` records the sound, `CONFIG=1` boots through CONFIG as a real FujiNet would, and `EXTRA` and `ROOM` put the proxies in the link.
- **`dossim.py`** runs a PC program in MAME's IBM PC with CGA (`DOSSIM_MAMEARGS="-isa1 vga"`, `DOSSIM_PROG=BARRVGA` for VGA; `DOSSIM_MACHINE=ibmpcjr` the PCjr), headless: the test scenes, screenshots, memory and screen dumps (`dosfield.py` decodes the field), sound (`DOSWAV=`). The test builds read a shot's fixture from the disk (`tools/dossim/fixture.py`: `FIX.BIN`, `SEGnn.BIN`). Scene 7 plays every effect, 6 the tunes, 9 the whistle.
- **`tools/dossim/refcheck.py`** is `refcheck.py` for either build; `-gate` runs every weapon on hilly and flat fields and with shields (99 shots), all at 0 pixels on both. MAME's 8088 is faster than a real one: its lags are not a PC's.
- **`tools/dosrig/rig.sh`** plays the PC live: MAME with FUJINET.SYS on its serial port, a copy of fujinet-pc (the rs232 build) on BoIP, the server and bots in a network namespace; `VGA=1`, `BAUD=9600`, `EXTRA` and `ROOM` as the Apple's.
- **`tools/dosrig/86box.sh`** times a shot on 86Box, whose machines keep a real PC's time: the 5150 (a 4.77 MHz 8088 with CGA), the PC2086 (an 8 MHz 8086 with VGA, `VMSET`), an XT with an 8-bit VGA. The slowest shot (MEGA MIRV on a flat field) ends about 0.6 s behind its script on the 5150 and 0.3 s on the PC2086. `LIVE=1` plays live and counts the serial bytes lost.
- **`tools/intvrig/rig.sh`** plays the Intellivision live, as `rig.sh` does the Atari, with a copy of fujinet-pc on BoIP and the FujiNet build of jzIntv. `EXTRA` runs `tools/rigs/cutproxy.py` or `dropproxy.py` in the namespace to drop the link.
