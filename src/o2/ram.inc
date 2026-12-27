; ram.inc -- where everything lives: 192 bytes in the console, and what of
; the cartridge's fixed half the display leaves (POKEd, and read back with
; MOVP through a getter in the same page): ROOM, MYNAME (band.inc), RING
; (core.inc), KEYBUF (vbl.inc).
;
; Internal RAM (64 bytes):
;   $00-$07  register bank 0: the main program
;   $08-$17  the stack, 8 levels: the interrupts take up to 2
;   $18-$1F  register bank 1: the interrupts' own (band.inc)
;   $20-$3C  below
;   $3D-$3F  the BIOS's
DLEFT   equ 020h                ; the reply's bytes not decoded yet,
DPOS    equ 021h                ; ...where the next one is
DBLK    equ 022h                ; the COBS block's data bytes to come
DFIRST  equ 023h                ; a zero stands before the next block: 1
DN      equ 024h                ; bytes of the frame so far, 3 at most
DS1     equ 025h                ; its sums
DS2     equ 026h
DL1     equ 027h                ; the last two bytes: the sums sent
DL2     equ 028h
DTYPE   equ 029h                ; its first three
DP1     equ 02Ah
DP2     equ 02Bh
DIX     equ 02Ch                ; the ring's place for the next
DROOM   equ 02Dh                ; ...how many more fit
DCNT    equ 02Eh                ; bytes left of this step
HAVE    equ 02Fh                ; the stream: received up to here,
USED    equ 030h                ; done up to here (both mod 256)
EPOCH   equ 031h
PLEFT   equ 032h                ; the player's: frames of this step to use
OPAT    equ 033h                ; ...the op's body in the ring,
OPLEN   equ 034h                ; ...its bytes,
BUDG    equ 035h                ; ...bytes of ops this step may still do
TMPI    equ 036h
ODIRTY  equ 037h                ; singles the vblank writes: OD_*
QEND    equ 038h                ; frames whose field is over
FRAMES  equ 039h                ; vblanks
QUIET   equ 03Ah                ; frames whose last band has run
MODE    equ 03Bh                ; MODE_*
SNDCNT  equ 03Ch                ; the sound: frames left
OD_ONE   equ 01h                ; the first six
OD_TWO   equ 02h                ; the last six
OD_ALL   equ 03h
MODE_PAL equ 080h

; External RAM (128 bytes): NAME equ PLACE, and the BYTES column that
; tools/o2/ledger.py adds up.
TXBUF   equ 000h                ; BYTES 33 a frame to send, with its sums
OLDPG   equ 021h                ; BYTES 1  farcall's caller's page
CURPG   equ 022h                ; BYTES 1  the page mapped at $800
TMP0    equ 023h                ; BYTES 1
TMP1    equ 024h                ; BYTES 1
TXTM    equ 025h                ; BYTES 1  1: a text screen is up
KLAST   equ 026h                ; BYTES 1  BIOS readkey's memory
KEY     equ 027h                ; BYTES 1  the key pressed this frame
JOY     equ 028h                ; BYTES 1  the stick now, J_*
JOYP    equ 029h                ; BYTES 1  ...last frame
JOYEV   equ 02Ah                ; BYTES 1  ...pressed since, or repeating
REP     equ 02Bh                ; BYTES 1
SNDQ    equ 02Ch                ; BYTES 1  a cue to sound; its next step
; the link (N_INIT zeroes NEVT to PTRK's end)
NLINK   equ 02Dh                ; BYTES 1  NL_*
NEVT    equ 02Eh                ; BYTES 1  1: the link is lost
NKIND   equ 02Fh                ; BYTES 1  the transaction out (NK_*)
NWAIT   equ 030h                ; BYTES 1  ...frames it has been out
NSEQ    equ 031h                ; BYTES 1  ...its sequence number
NSTAT   equ 032h                ; BYTES 1  frames to the next STATUS
NHELLO  equ 033h                ; BYTES 1  ...to HELLO again (0: answered)
NGAP    equ 034h                ; BYTES 1  FL_GAP, FL_PING
NTOLD   equ 035h                ; BYTES 1  frames since the last report,
NTUSED  equ 036h                ; BYTES 1  ...what it said
NTHAVE  equ 037h                ; BYTES 1
QUIETL  equ 038h                ; BYTES 1  frames since a frame came
QUIETH  equ 039h                ; BYTES 1
QPING   equ 03Ah                ; BYTES 1  pairs of frames to the next ping
ASEQ    equ 03Bh                ; BYTES 1  the last action's number,
ASTAT   equ 03Ch                ; BYTES 1  ...0 answered, 1 to send, 2 sent
AAGE    equ 03Dh                ; BYTES 1  ...frames ago
AACT    equ 03Eh                ; BYTES 4  ...itself
PACT    equ 042h                ; BYTES 4  the one after it (0: none)
; the player
PWAIT   equ 046h                ; BYTES 1  frames to wait
PSEEN   equ 047h                ; BYTES 1  FRAMES at the last step
PEND    equ 048h                ; BYTES 1  an op the main loop is to do
PLATE   equ 049h                ; BYTES 1  a picture's bands wait: 1
PLAT    equ 04Ah                ; BYTES 1  ...their place in the ring
PTRK    equ 04Bh                ; BYTES 36 two shells: x's place, speed (24
TRKLEN  equ 18                  ; bits), pull (16), y's, frames, attribute
; the aim
AIMON   equ 06Fh                ; BYTES 1
AIMOP   equ 070h                ; BYTES 8  TO_AIM's bytes
AIMY    equ AIMOP
AIMX    equ AIMOP+1
AIMAT   equ AIMOP+2
ANGLE   equ AIMOP+3
POWER   equ AIMOP+4
MOST    equ AIMOP+6
AIMD    equ 078h                ; BYTES 1  1: to be drawn
AIMT    equ 079h                ; BYTES 1  frames to telling it (0: told)
HELD    equ 07Ah                ; BYTES 1  repeats since the stick moved
LPOS    equ 07Bh                ; BYTES 1  our own screens: the next chunk's
LPAGE   equ 07Ch                ; BYTES 1  place
KHAVE   equ 07Dh                ; BYTES 1  what the appkeys had: KH_*
SPARE   equ 07Eh                ; BYTES 0

J_UP    equ 01h
J_DOWN  equ 02h
J_LEFT  equ 04h
J_RIGHT equ 08h
J_FIRE  equ 10h
K_NONE  equ 0FFh
KH_NAME equ 1
KH_ROOM equ 2
NL_UP    equ 1
NL_HEARD equ 2
NK_READ   equ 1
NK_STATUS equ 2
NK_WRITE  equ 3
KEYLEN  equ 64
