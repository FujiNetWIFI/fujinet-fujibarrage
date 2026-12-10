; bdefs.inc -- what every bank of the FujiBarrage 2600 client agrees on.
; EQUATES ONLY: included before the ORG, next to vcs.inc and fujinet.inc.
;
; THE ZERO PAGE IS THE BINDING LIMIT: 128 bytes with the stack. Persistent
; cells are allocated in order from $80 by VAR; what is left above them is
; the POOL, which the kernel's per-frame cells and every hop's scratch share
; (a hop never overlaps the kernel's pass). tools/a26/checkzp.py checks it.
;
; The cartridge's planes ($1800-$1AFF, six x 128 bytes) are the rest of the
; memory a client can read: the field's six PF tables (bytes 0-79), the HUD's
; text rows (14-16 = bytes 84-101) and small tables (bytes 102-127).

; ---------------- the banks (32K: fifteen 2K banks + the fixed half) ----
BKBOOT  EQU     0               ; cold start, appkeys, the socket
BKFIELD EQU     1               ; the field kernel, its frame and the HUD rows
BKTERR  EQU     2               ; TERRAIN entries into the planes; player 1's jobs
BKNET   EQU     3               ; the link: transactions, frames out
BKDEC   EQU     4               ; frames in: the decoder and the state
BKSCR   EQU     5               ; the text screens
BKPLAY  EQU     6               ; input, sound, the screens' logic
BKJOBS  EQU     7               ; player 1's jobs and the tanks' marks
BKPLYR  EQU     8               ; the shot player
BKUI    EQU     9               ; the field's HUD
BKSHOP  EQU     10              ; the shop and the results
BKSET   EQU     11              ; the settings
BKSND   EQU     12              ; the sound
BKKEYS  EQU     13              ; the name keyboard
BKTEST  EQU     14              ; (TEST builds) the offline scenes
NBANKS  EQU     15

MGOTO   EQU     FNTAIL          ; the trampoline, first thing in the tail
KGO     EQU     MGOTO+3         ; the same switch, the stack left alone

; A bank switch is a jump; where the bank entered carries on is data in MENT.
ENCOLD  EQU     0               ; power-on: boot
ENFRAME EQU     1               ; a display bank: carry on into the next frame
ENWORK  EQU     2               ; a work bank: do this frame's hop
ENENTER EQU     3               ; a display bank: a new screen, set it up
ENVB    EQU     4               ; the field: back from the vblank's hop
ENTEST  EQU     5               ; the boot bank: the spike's per-frame scene step
ENTALL  EQU     6               ; the terrain bank: every unit of a request, now
ENBLANK EQU     7               ; a display bank: the blank first frame's set-up is done
ENJOBS  EQU     8               ; the terrain bank: the vblank's hop (units, FSETUP)
ENLOAD  EQU     9               ; the terrain bank: a blank picture's work (jobs, units)
ENUNIT  EQU     10              ; the terrain bank: the overscan's units (a shot)
ENLINK  EQU     11              ; a text screen: a blank picture for the link
ENLEAVE EQU     12              ; the screens bank: the 36 columns off, then the field
ENREDO  EQU     13              ;   (a blank frame's next: ENENTER again,
ENRELV  EQU     14              ;   ENLEAVE again,
ENGONE  EQU     15              ;   the field's ENENTER)
; MRET = (bank << 4) | entry code: where a work bank hands back to

; ---------------- persistent zero page ----------------
ZPC     SET     $80
VAR     MACRO   name,size
name    EQU     ZPC
ZPC     SET     ZPC+size
        ENDM

; the system
        VAR     FNSEQ,1         ; the sequence a transaction waits for
        VAR     MTMP,1          ; scratch: any routine may clobber it
        VAR     MTMP2,1
        VAR     MENT,1          ; EN*: what the bank entered should do
        VAR     MRET,1          ; where a work bank hands back to
        VAR     MFRAME,1        ; free-running frame counter (8 bits)
        VAR     INCUR,1         ; input levels, active high: IN_*
        VAR     INPREV,1
        VAR     MSCR,1          ; the screen showing (SC_*)
; sound
        VAR     SNDE,1          ; the effect's step (0: none)
        VAR     SNDT,1          ; the tune's step (0: none)
        VAR     SNDC,1          ; the tune's note clock
; the link
        VAR     LREQ,1          ; the transaction in flight (LQ_*), 0 = none, $FF held
        VAR     LTMO,1          ; frames it has been out
        VAR     LPOLL,1         ; frames until the next STATUS
        VAR     LPING,1         ; keepalive clock (2-frame units)
        VAR     LCRED,1         ; bytes taken from the stream, mod 256
        VAR     LCRSNT,1        ; ...as last told to the server
        VAR     LFLAGS,1        ; LF_*
        VAR     LACT,1          ; the queued action (ACT_*), 0 = none
        VAR     LASEQ,1         ; the last action's sequence
        VAR     LARG,1          ; its argument (a weapon, an item, a setting)
        VAR     LARG2,1         ; (SET: the value)
        VAR     LF2,1           ; LF2_*: more link flags
; the game state kept in RAM (the rest: the planes and PB_STORE)
        VAR     PHASE,1
        VAR     TURN,1
        VAR     MYSEAT,1        ; $FF until a commit says
        VAR     HOST,1
        VAR     SKY,1
        VAR     TV,1            ; the field's terrain version ($FF: none)
        VAR     WINDL,1
        VAR     WINDH,1
        VAR     RESULT,1
        VAR     TIMER,1
        VAR     RFLAGS,1        ; RF_*: what the screens must redraw
        VAR     MSEL,1          ; a menu's cursor (the room list's row)
        VAR     MSHOW,1         ; a menu's last drawn value ($FF: draw again)
; the local aim
        VAR     AIMA,1
        VAR     AIMP,2
        VAR     WEAPON,1
        VAR     AIMH,1          ; frames the stick has been held
        VAR     ZTERR,8         ; the terrain unit's request
; the decoder between frames, overlaid by the shot player while a segment
; plays (the link is held then: nothing arrives)
        VAR     ZPLAY,39
PERSIST EQU     ZPC
; the segment to ack (the decoder's, kept by the player)
DSID    EQU     ZPLAY+37
DSEG    EQU     ZPLAY+38
; the shot player's cells (player.asm), valid while LF_PLAY: two tracks
; (X, Y 12.12, VX, VY: 24-bit, little-endian; N = steps left + 1, 0 off;
; their AX/AY in the planes), the script's cursor and clock, a fireball, a
; flash, the talk's time. Saved to PB_SAVE between a shot's segments.
TRKSZ   EQU     13
T0X     EQU     ZPLAY+0
T0Y     EQU     ZPLAY+3
T0VX    EQU     ZPLAY+6
T0VY    EQU     ZPLAY+9
T0N     EQU     ZPLAY+12
T1X     EQU     ZPLAY+13
T1Y     EQU     ZPLAY+16
T1N     EQU     ZPLAY+25
PPC     EQU     ZPLAY+26        ; the next script byte (PB_SCRIPT)
PWAIT   EQU     ZPLAY+27        ; frames until the ops run (0: 256)
PBEH    EQU     ZPLAY+28        ; frames the script is behind the clock
PFL     EQU     ZPLAY+29        ; PL_*
FBX     EQU     ZPLAY+30        ; the fireball: its colour clock (player 0),
FBY     EQU     ZPLAY+31        ;   its top row,
FBS     EQU     ZPLAY+32        ;   NUSIZ0,
FBN     EQU     ZPLAY+33        ;   frames left (0: none)
FLC     EQU     ZPLAY+34        ; a flash: its colour,
FLN     EQU     ZPLAY+35        ;   frames left
TKN     EQU     ZPLAY+36        ; the talk's clock (ui.asm), 2 frames a tick
PSAVEN  EQU     36              ; saved: ZPLAY+0..35 (not TKN: it runs on)
PL_MID  EQU     $01             ; a frame's ops are under way
PL_SET  EQU     $02             ; a SETTLE's columns are being written
; the decoder's cells
RPOS    EQU     ZPLAY+0         ; the next reply byte
RLEFT   EQU     ZPLAY+1         ; reply bytes still to decode
DST     EQU     ZPLAY+2         ; DS_*: where in a frame the decoder is
DCNTP   EQU     ZPLAY+3         ; the COBS block's bytes left (across READs)
DS1P    EQU     ZPLAY+4         ; the sums so far
DS2P    EQU     ZPLAY+5
DTYP    EQU     ZPLAY+6         ; the frame's type
DHN     EQU     ZPLAY+7         ; header bytes taken
DOFFL   EQU     ZPLAY+8         ; a Q run's state offset
DOFFH   EQU     ZPLAY+9
DQLEN   EQU     ZPLAY+10        ; its bytes left
DH1     EQU     ZPLAY+11        ; the two newest bytes, held back: a frame's
DH2     EQU     ZPLAY+12        ;   last two are its sums
DHB     EQU     ZPLAY+13        ; how many are held (0-2)
DHDR0   EQU     ZPLAY+14        ; 8: the frame's first header bytes
; ---------------- the pool ----------------
POOL    EQU     ZPC
STKLOW  EQU     $F8             ; the stack is $F8-$FF (8 bytes)
POOLEND EQU     STKLOW

; the field kernel's per-frame cells (set in the vblank)
P0PTR   EQU     POOL+0          ; 2: player 0's padded shape - its top row + 1
NPTR    EQU     POOL+2          ; 2: player 1's nibble plane (plane 0 or 3) + 1
VARPTR  EQU     POOL+4          ; 2: the next seam's line B (a RESP1 variant)
NEXTEV  EQU     POOL+6          ; the row at which the next seam starts (80: none)
JOBI    EQU     POOL+7          ; the job whose seam comes next
S0Y     EQU     POOL+8          ; the shells' rows ($FF: none): missile 0
S1Y     EQU     POOL+9          ;   and missile 1
P0X     EQU     POOL+10         ; the shooter's colour clock (FSETUP's inputs,
P0TOP   EQU     POOL+11         ;   from the vblank's hop),
P0SH    EQU     POOL+12         ;   its shape (angle bucket)
P0REF   EQU     POOL+13         ;   and REFP0 (8: facing left)
M0X     EQU     POOL+14         ; the shells' colour clocks
M1X     EQU     POOL+15
KPOOLE  EQU     POOL+16
P1ROW0  EQU     POOL+16         ; player 1's row 0 (the kernel's first X)
; The kernel skips nothing through a pointer, but keep P0PTR off the cart's
; write pages anyway: (P0PTR & $1F) must not be $1D/$1E.
        IF      ((P0PTR&$1F) = $1D) || ((P0PTR&$1F) = $1E)
        ERROR   "P0PTR sits on an address the cart decodes"
        ENDIF
; the text kernel's cells (live through text rows: after the field's cells)
MLINE   EQU     POOL+16
PAD3    EQU     MLINE
SAVSP   EQU     POOL+17
; the transport's set-up (tailcore.inc: FNBEG, FNGO); a hop's, never the kernel's
FNDEV   EQU     POOL+0
FNCMD   EQU     POOL+1
FNNPR   EQU     POOL+2
FNTMO   EQU     POOL+3
FNCNT   EQU     POOL+4
; boot / test scratch
BPTR    EQU     POOL+18         ; 2: a ROM pointer
BCNT    EQU     POOL+20
; a blit's destination and count (blit.inc): the pool's top
CBD     EQU     POOL+27         ; 2
CBC     EQU     POOL+29
        IF      POOL+31 > POOLEND
        ERROR   "the zero page overruns the stack"
        ENDIF
POOLFREE EQU    POOLEND-POOL-31 ; (bytes the pool has beyond its users: the ledger)
        IF      ZPLAY+39 <> POOL
        ERROR   "the player's cells and the pool disagree"
        ENDIF

; the terrain unit (terrain.asm): the request, persistent (ZTERR) ...
TBUF    EQU     ZTERR+0         ; FP_SELn: the path buffer holding the entries
TCUR    EQU     ZTERR+1         ; its offset of the next entry byte
TWIN    EQU     ZTERR+2         ; the offset the plane window holds (> WINMAX:
                                ;   none; the player reads PB_SCRIPT through it)
TCOL    EQU     ZTERR+3         ; the next column
TEND    EQU     ZTERR+4         ; one past the last
TROW    EQU     ZTERR+5         ; a column written in slices (SPASS): $80 |
                                ;   the next row (0: its first slice)
TBEND   EQU     ZTERR+6         ;   and the end of the rows it changes
TRES    EQU     ZTERR+7         ; ticks SPASS's caller keeps for after it
; ... and a unit's scratch (the pool: a unit never overlaps the kernel)
PP      EQU     POOL+0          ; 2: the plane being rewritten
TPL     EQU     POOL+2          ; its number 0-5 (= the PF register)
TM      EQU     POOL+3          ; the column's mask
TMSK    EQU     POOL+4          ; the pass's columns
KEEP    EQU     POOL+5          ; the bits the pass keeps
RUN     EQU     POOL+6          ; the pass's columns that are dirt at this row
NEXTR   EQU     POOL+7          ; the next event's row
EVN     EQU     POOL+8          ; events (row-sorted toggles) in the pass
YST     EQU     POOL+9          ; the rows the pass writes: YST..YSTOP-1
YSTOP   EQU     POOL+10
NEV     EQU     6
EVR     EQU     POOL+11         ; NEV: the rows
EVM     EQU     POOL+17         ; NEV: the masks toggled there
TPN     EQU     POOL+23         ; a long entry: its pairs left,
TPC     EQU     POOL+24         ;   this chunk's,
TLAST   EQU     POOL+25         ;   and the end row of its last pair
SMSK    EQU     POOL+26         ; a pass's columns that are simple (SIMPLE)
; the decoder's fast path (sdec.inc): hop scratch
DPTR    EQU     POOL+0          ; 2: the encoded frame
DLEN    EQU     POOL+2          ; decoded bytes left before its sums
DCNT    EQU     POOL+3          ; the COBS block's bytes left
DS1     EQU     POOL+4          ; the Fletcher sums
DS2     EQU     POOL+5
DHDR    EQU     POOL+6          ; header bytes still to take
DTYPE   EQU     POOL+7
DRUN    EQU     POOL+8
DBAD    EQU     POOL+21         ; (the spike) frames whose sums failed
WINB    EQU     102             ; the plane window: plane 0, bytes 102-117
WINLEN  EQU     16
WINMAX  EQU     256-WINLEN      ; a window starts at most here (TWIN above: none)
WIN     EQU     FNTEXT+WINB

; the link scratch (net.asm): a frame is built in RAW over FNDEV.. (FNBEG
; is done with them by then)
RAW     EQU     POOL+0          ; up to 12 bytes
KT0     EQU     POOL+12
KT1     EQU     POOL+13
KT2     EQU     POOL+14
KT3     EQU     POOL+15

; ---------------- the link ----------------
LQ_NONE EQU     0
LQ_WRITE EQU    1
LQ_STAT EQU     2
LQ_READ EQU     3
LQ_OPEN EQU     4
LF_CONN EQU     $01             ; the socket is open
LF_HELLO EQU    $02             ; a HELLO must go out
LF_RESYNC EQU   $04             ; an R must go out
LF_GOT  EQU     $08             ; a state has been committed
LF_HOLD EQU     $10             ; CAP_HOLD: a segment is whole; nothing until D
LF_LOST EQU     $20             ; the link is dead
LF_LIST EQU     $40             ; a T (list rooms) must go out
LF_BYE  EQU     $80             ; a B must go out
LF_DONE EQU     $01             ; (in LF2) a D must go out
LF_AIM  EQU     $02             ; (in LF2) the aim changed: an AIM must go out
LF_PLAY EQU     $04             ; (in LF2) a segment plays (the player owns ZPLAY)
LF_PNEW EQU     $08             ; (in LF2) a segment is whole: play it
LF_LSEG EQU     $10             ; (in LF2) it is the shot's last
LF_SAVED EQU    $20             ; (in LF2) PB_SAVE holds the player's cells
LF_SBAD EQU     $40             ; (in LF2) the segment lost a frame: not played
LF_JOBS2 EQU    $80             ; (in LF2) the jobs' second blank picture is due
        IFNDEF  TEST
TEST    EQU     0               ; (1: bank 14 plays a refview fixture offline)
        ENDIF
        IFNDEF  DEVROOMS
DEVROOMS EQU    0
        ENDIF
CATLEN  EQU     1612            ; the catalog's length (tools/a26/mkcat.py checks)

; ---------------- the screens ----------------
SN_TITLE EQU    1               ; (never shown)
SN_NAME EQU     2
SN_ROOMS EQU    3
SN_CONN EQU     4
SN_WAIT EQU     5
SN_LOST EQU     6
SN_SHOP EQU     7
SN_RESULT EQU   8
SN_PLAY EQU     9               ; (never shown: M1's stand-in for the field)
SN_SET  EQU     10              ; the room's settings (SELECT in the room)
SN_FIELD EQU    $10
SNROWS  EQU     14              ; text screens: the 36-column kernel's 14 rows
KDONE   EQU     $FE             ; MSEL on SN_NAME: the keyboard's name is done

; NAME and ROOM (HELLO's): the planes, bytes 120-127 of planes 1 and 2
NAMEP   EQU     FNTEXT+1*$80+120
ROOMP   EQU     FNTEXT+2*$80+120
NAMEB   EQU     1*$80+120       ; (as blit destinations)
ROOMB   EQU     2*$80+120

; RFLAGS: what the screens must redraw
RF_STATE EQU    $01             ; a whole state was committed
RF_PHASE EQU    $02             ; the phase changed
RF_SEATS EQU    $04             ; the seats (who sits, the host, the turn)
RF_TIMER EQU    $08
RF_ERROR EQU    $10             ; an E frame: EERR
RF_LOAD EQU     $20             ; the field loads: its pictures are blank
RF_JOBS EQU     $40             ; the tanks changed: player 1's jobs again
RF_HUD  EQU     $80             ; the HUD's rows again

IN_UP   EQU     $01
IN_DOWN EQU     $02
IN_LEFT EQU     $04
IN_RIGHT EQU    $08
IN_FIRE EQU     $10
IN_RESET EQU    $20
IN_SELECT EQU   $40

; ---------------- the television standard ----------------
        IFNDEF  PAL
PAL     EQU     0
        ENDIF
        IF      PAL
VBTIM   EQU     74              ; timer ticks (64 cycles) for the vblank,
OSTIM   EQU     62              ;   the overscan,
        ELSE
VBTIM   EQU     43
OSTIM   EQU     35
        ENDIF
VITIM   EQU     227             ;   and the 192 visible lines

; ---------------- the planes ----------------
FROWS   EQU     80              ; the field's rows (2 lines each), plane bytes 0-79
MT0     EQU     FNTEXT+0*$80    ; PF0 left (its low nibble: player 1, even frames)
MT1     EQU     FNTEXT+1*$80    ; PF1 left
MT2     EQU     FNTEXT+2*$80    ; PF2 left
MT3     EQU     FNTEXT+3*$80    ; PF0 right (its low nibble: player 1, odd frames)
MT4     EQU     FNTEXT+4*$80    ; PF1 right
MT5     EQU     FNTEXT+5*$80    ; PF2 right
HUDROW  EQU     14              ; the HUD's three text rows: 14-16
; The tables above the HUD (the text screens are the 36-column kernel's own
; text, so the planes keep everything through them):
;   plane 0, 102-117  the window (a path buffer read back through a PATHPOKE)
;   plane 0, 118-127  TEN: each seat's energy
;   planes 1-5, 102-113  player 1's jobs: two lists (even frames from 0, odd
;                     from JLIST), a byte each in its own plane
;   plane 1, 114-115  JX0: each list's first job's colour clock
;   planes 3-5, 114-123  TX (bit 7: alive), TY, TA: each seat's place
;   planes 1-2, 120-127  NAME, ROOM (the HELLO's)
JLIST   EQU     6
JB      EQU     102
SROW    EQU     FNTEXT+1*$80+JB ; the row a job's seam starts on (its top - 3)
SCOL    EQU     FNTEXT+2*$80+JB ; its colour
SHM     EQU     FNTEXT+3*$80+JB ; HMP1 for its late HMOVE (motion (n^8) left)
SVL     EQU     FNTEXT+4*$80+JB ; its seam's line B: a RESP1 variant
SVH     EQU     FNTEXT+5*$80+JB
JX0     EQU     FNTEXT+1*$80+114 ; job 0's colour clock, per list (2 bytes)
SEAMH   EQU     3               ; a seam's rows
TENB    EQU     0*$80+118       ; the seat tables, as plane offsets (blits)
TXB     EQU     3*$80+114
TYB     EQU     4*$80+114
TAB     EQU     5*$80+114
TEN     EQU     FNTEXT+TENB     ; ... and as addresses
TX      EQU     FNTEXT+TXB
TY      EQU     FNTEXT+TYB
TA      EQU     FNTEXT+TAB
TX_ALIVE EQU    $80
SWPNB   EQU     1*$80+116       ; the shooter's weapon (plane 1, 116)
SWPN    EQU     FNTEXT+SWPNB
OWNEDB  EQU     2*$80+114       ; what I own: a bit an item, 48 (plane 2, 114-119)
OWNED   EQU     FNTEXT+OWNEDB
MYFLB   EQU     1*$80+117       ; my seat's P_FLAGS (plane 1, 117)
ARMSB   EQU     1*$80+118       ; the room's arms level (plane 1, 118)
PENDB   EQU     1*$80+119       ; the phase as decoded, PHASE from the commit
PEND    EQU     FNTEXT+PENDB    ;   (a garbled frame switches no screen)
ARMS    EQU     FNTEXT+ARMSB
; the shop's and the settings' values (bytes 90-101: the HUD's last rows on
; the field, the screens bank zeroes them for a text screen): my stock (item
; k: plane k/12, byte SHCNT + k%12), my cash (LE32) and the round
SHCNT   EQU     90
SHCASHB EQU     4*$80+90
SHRNDB  EQU     4*$80+94
SHCASH  EQU     FNTEXT+SHCASHB
SHRND   EQU     FNTEXT+SHRNDB
MYFL    EQU     FNTEXT+MYFLB
; the items line's (plane 3, 124-127): the next shot's guidance and target
; (I_NONE / FF: none), the item showing, what the line is doing (IM_*)
IGUIDEB EQU     3*$80+124
ITARGB  EQU     3*$80+125
IITEMB  EQU     3*$80+126
IMENUB  EQU     3*$80+127
IGUIDE  EQU     FNTEXT+IGUIDEB
ITARGET EQU     FNTEXT+ITARGB
IITEM   EQU     FNTEXT+IITEMB
IMENU   EQU     FNTEXT+IMENUB
IM_OFF  EQU     0
IM_ITEM EQU     1               ; left/right: the item; FIRE: use it
IM_TARG EQU     2               ; left/right: the target; FIRE: done
IM_DRIVE EQU    3               ; left/right: drive (fuel); FIRE: done
; SIMPLE: byte 81 of each field plane, a bit per column (COLMSK): the column
; is dirt from some row to the bottom, or none -- a settle then rewrites only
; the rows between its old and new tops (SPASS). (Bytes 80-83 are no field
; row, and the HUD's text rows start at 84.)
SIMB    EQU     81
; the talk (field only: bytes 82-83 are text row 13 on a text screen; set on
; entering the field): its length in PB_NAMES from TKBASE ("NAME: text"; 0:
; a short one drawn once), the bytes of it copied so far + 1 (OPTALK; 0:
; none), and the window drawn (its first character)
TKLB    EQU     0*$80+82
TKCB    EQU     0*$80+83
TKSB    EQU     1*$80+82
TKL     EQU     FNTEXT+TKLB
TKC     EQU     FNTEXT+TKCB
TKS     EQU     FNTEXT+TKSB
TKBASE  EQU     80              ; after the ten names
TKSTART EQU     $FF             ; (TKN: a new phrase, its clock not set yet)
; the tracks' AX, AY (the ARC's, as sent: 16-bit, little-endian): planes 4
; and 5, bytes 124-127
T0AB    EQU     4*$80+124
T1AB    EQU     5*$80+124
T0AX    EQU     FNTEXT+T0AB
T1AX    EQU     FNTEXT+T1AB

; ---------------- colours ----------------
C_TEXT  EQU     $0E
C_SKY   EQU     $84
C_DIRT  EQU     $D6
C_P0    EQU     $1C             ; the shooter (the seat's colour in the game)

; path buffers
PB_STAGE EQU    FP_SEL2         ; streams into the planes
PB_TERR EQU     FP_SEL3         ; TERRAIN entries (G frames)
PB_HOST EQU     FP_SEL3         ; (the server's host, until the socket opens)
PB_NAMES EQU    FP_SEL0         ; the seats' names
PB_SCRIPT EQU   FP_SEL1         ; the segment being played
PB_SAVE EQU     FP_SEL3         ; (the player's cells between segments)
