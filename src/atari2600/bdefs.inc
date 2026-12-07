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
BKBOOT  EQU     0               ; cold start (the spike: the canned scene)
BKFIELD EQU     1               ; the field kernel, its frame and the HUD rows
BKTERR  EQU     2               ; TERRAIN entries into the field's planes
NBANKS  EQU     15

MGOTO   EQU     FNTAIL          ; the trampoline, first thing in the tail

; A bank switch is a jump; where the bank entered carries on is data in MENT.
ENCOLD  EQU     0               ; power-on: boot
ENFRAME EQU     1               ; a display bank: carry on into the next frame
ENWORK  EQU     2               ; a work bank: do this frame's hop
ENENTER EQU     3               ; a display bank: a new screen, set it up
ENVB    EQU     4               ; the field: back from the vblank's hop
ENTEST  EQU     5               ; the boot bank: the spike's per-frame scene step
ENTALL  EQU     6               ; the terrain bank: every unit of a request, now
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
; reserved for the real client (the M0 ledger: docs in checkzp.py)
        VAR     ZSOUND,3        ; sound
        VAR     ZLINK,10        ; the link
        VAR     ZGAME,12        ; the game state kept in RAM
P0X     EQU     ZGAME+0         ; (the spike's) the shooter's colour clock,
P0TOP   EQU     ZGAME+1         ;   its top row,
P0SH    EQU     ZGAME+2         ;   its shape (angle bucket)
P0REF   EQU     ZGAME+3         ;   and REFP0 (8: facing left)
        VAR     ZAIM,4          ; the local aim
        VAR     ZTERR,8         ; the terrain unit queue
        VAR     ZPLAY,44        ; the decoder, overlaid by the shot player
M0X     EQU     ZPLAY+0         ; (the spike's) the shells' colour clocks
M1X     EQU     ZPLAY+1
PERSIST EQU     ZPC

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
KPOOLE  EQU     POOL+10
; The kernel skips nothing through a pointer, but keep P0PTR off the cart's
; write pages anyway: (P0PTR & $1F) must not be $1D/$1E.
        IF      ((P0PTR&$1F) = $1D) || ((P0PTR&$1F) = $1E)
        ERROR   "P0PTR sits on an address the cart decodes"
        ENDIF
; the text kernel's cells (live through the HUD rows)
MLINE   EQU     POOL+10
PAD3    EQU     MLINE
SAVSP   EQU     POOL+11
; the transport's set-up (tailcore.inc: FNBEG, FNGO); a hop's, never the kernel's
FNDEV   EQU     POOL+0
FNCMD   EQU     POOL+1
FNNPR   EQU     POOL+2
FNTMO   EQU     POOL+3
FNCNT   EQU     POOL+4
; boot / test scratch
BPTR    EQU     POOL+15         ; 2: a ROM pointer
BCNT    EQU     POOL+17
; a blit's destination and count (blit.inc): the pool's top
CBD     EQU     POOL+27         ; 2
CBC     EQU     POOL+29
        IF      POOL+30 > POOLEND
        ERROR   "the zero page overruns the stack"
        ENDIF

; the terrain unit (terrain.asm): the request, persistent (ZTERR) ...
TBUF    EQU     ZTERR+0         ; FP_SELn: the path buffer holding the entries
TCUR    EQU     ZTERR+1         ; its offset of the next entry byte
TWIN    EQU     ZTERR+2         ; the offset the plane window holds ($FF: none)
TCOL    EQU     ZTERR+3         ; the next column
TEND    EQU     ZTERR+4         ; one past the last
TPN     EQU     ZTERR+5         ; a long entry: its pairs left,
TPC     EQU     ZTERR+6         ;   this chunk's,
TLAST   EQU     ZTERR+7         ;   and the end row of its last pair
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
NEV     EQU     8
EVR     EQU     POOL+11         ; NEV: the rows
EVM     EQU     POOL+19         ; NEV: the masks toggled there
; the decoder's fast path (sdec.inc): hop scratch
DPTR    EQU     POOL+0          ; 2: the encoded frame
DLEN    EQU     POOL+2          ; decoded bytes left before its sums
DCNT    EQU     POOL+3          ; the COBS block's bytes left
DS1     EQU     POOL+4          ; the Fletcher sums
DS2     EQU     POOL+5
DHDR    EQU     POOL+6          ; header bytes still to take
DTYPE   EQU     POOL+7
DRUN    EQU     POOL+8
DBAD    EQU     ZGAME+5         ; (the spike) frames whose sums failed
WINB    EQU     102             ; the plane window: plane 0, bytes 102-127
WINLEN  EQU     26
WIN     EQU     FNTEXT+WINB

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
; player 1's jobs: two lists (even frames from 0, odd from 8), a byte each in
; its own plane, bytes 102-117
JLIST   EQU     8
JB      EQU     102
SROW    EQU     FNTEXT+1*$80+JB ; the row a job's seam starts on (its top - 3)
SCOL    EQU     FNTEXT+2*$80+JB ; its colour
SHM     EQU     FNTEXT+3*$80+JB ; HMP1 for its late HMOVE (motion (n^8) left)
SVL     EQU     FNTEXT+4*$80+JB ; its seam's line B: a RESP1 variant
SVH     EQU     FNTEXT+5*$80+JB
JX0     EQU     FNTEXT+1*$80+118 ; job 0's colour clock, per list (2 bytes)
SEAMH   EQU     3               ; a seam's rows

; ---------------- colours ----------------
C_TEXT  EQU     $0E
C_SKY   EQU     $84
C_DIRT  EQU     $D6
C_P0    EQU     $1C             ; the shooter (the seat's colour in the game)

; path buffers
PB_STAGE EQU    FP_SEL2         ; streams into the planes
PB_TERR EQU     FP_SEL3         ; TERRAIN entries (G frames)
PB_SCRIPT EQU   FP_SEL1         ; the segment being played
