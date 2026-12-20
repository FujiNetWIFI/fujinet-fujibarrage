; netdec.asm -- bank 4: frames in. The reply window's bytes (RPOS, RLEFT)
; decoded a COBS block at a time, as far as the frame's time allows, then
; back to the display bank (MRET).
;
; A frame is COBS(type, payload, sum1, sum2) then 0. The decoder keeps its
; place across hops and across READs (a frame split by TCP is common on the
; internet): the COBS block's count (DCNTP), the sums, and the two newest
; bytes HELD BACK (DH1/DH2) -- a frame's last two are its sums, so a byte is
; acted on only once two newer ones have come. CATALOG frames (K, 1612 bytes
; after every HELLO; the catalog is in ROM) are skipped a block at a time.
;
; The STATE is not kept: each byte goes where it is needed (SDEST): a zero
; page cell, a plane table (a POKE), the screen showing, or nowhere. A screen
; that needs what it did not see asks for the whole STATE again (R).
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"
        INCLUDE "scrpos.inc"

UMIN    EQU     12              ; ticks a step needs (a 32-byte run and home)
RUNMAX  EQU     32

        ORG     $1000
DENTRY: jsr     DECODE
        lda     MRET            ; back: MRET = bank << 4 | entry
        and     #$0F
        sta     MENT
        lda     MRET
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        jmp     MGOTO

; ---------------------------------------------------------------------------
; DECODE -- steps while the reply has bytes and the frame has time.
DECODE:
DC1:    lda     LFLAGS
        and     #LF_HOLD        ; a segment is whole or plays: nothing comes
        bne     DC9             ;   now (and the player owns the cells)
        lda     RLEFT
        beq     DC9
        bit     TIMINT          ; (the latch first: INTIM past zero clears it)
        bmi     DC9
        lda     INTIM
        cmp     #$F0            ; a blank frame's timer
        bcs     DC2
        cmp     #UMIN
        bcc     DC9
DC2:    jsr     STEP
        jmp     DC1
DC9:    rts

; STEP -- one code byte, or one run of a block's data bytes.
STEP:   ldy     RPOS
        lda     DST
        bne     ST2
; a frame starts: its first code
        lda     FNRPLY,y
        jsr     TAKE1
        cmp     #0
        beq     ST9             ; (a stray 0: frames start after it)
        sec
        sbc     #1
        sta     DCNTP
        lda     #0
        sta     DS1P
        sta     DS2P
        sta     DHB
        sta     DHN
        lda     #1
        sta     DST
ST9:    rts
ST2:    lda     DCNTP
        bne     ST4
; a block ended: the next code, or the frame's end
        lda     FNRPLY,y
        jsr     TAKE1
        cmp     #0
        beq     FEND
        sec
        sbc     #1
        sta     DCNTP
        lda     #0              ; the block before had an implied 0 (a frame
        jmp     FEED            ;   is too short for a 254-byte block)
; a run: min(the block's bytes, the reply's, RUNMAX)
ST4:    lda     DTYP            ; a catalog frame past its type: skip the run
        cmp     #CS_CATALOG
        bne     ST5
        lda     DHN
        beq     ST5
        lda     DCNTP
        cmp     RLEFT
        bcc     ST4A
        lda     RLEFT
ST4A:   sta     MTMP
        jsr     TAKEN
        lda     DCNTP
        sec
        sbc     MTMP
        sta     DCNTP
        rts
ST5:    lda     FNRPLY,y        ; (one byte at a time through FEED: the
        jsr     TAKE1           ;   handlers' fast paths are in them)
        dec     DCNTP
        jmp     FEED

; TAKE1 -- one reply byte consumed (A kept); TAKEN -- MTMP of them.
TAKE1:  inc     RPOS
        dec     RLEFT
        inc     LCRED
        rts
TAKEN:  lda     RPOS
        clc
        adc     MTMP
        sta     RPOS
        lda     RLEFT
        sec
        sbc     MTMP
        sta     RLEFT
        lda     LCRED
        clc
        adc     MTMP
        sta     LCRED
        rts

; FEED -- a decoded byte A into the hold-back; the oldest one out to EMIT.
FEED:   ldx     DHB
        cpx     #2
        bcc     FD1
        tax
        lda     DH1
        pha
        lda     DH2
        sta     DH1
        stx     DH2
        pla
        jmp     EMIT
FD1:    sta     DH1,x
        inc     DHB
        rts

; FEND -- the frame's 0: the held bytes are its sums.
FEND:   lda     #0
        sta     DST
        lda     DHB
        cmp     #2
        bcc     FE8             ; too short: nothing to act on
        lda     DTYP
        cmp     #CS_CATALOG
        beq     FE9             ; (not summed: dropped anyway)
        lda     DS1P            ; end-around carry leaves 255 for 0
        cmp     #$FF
        bne     FE1
        lda     #0
FE1:    cmp     DH1
        bne     FE8
        lda     DS2P
        cmp     #$FF
        bne     FE2
        lda     #0
FE2:    cmp     DH2
        bne     FE8
        jmp     FGOOD
FE8:    lda     DTYP            ; a bad frame: the whole state again (a
        cmp     #CS_SCRIPT      ;   segment's: all of it, from its start)
        bne     FE8A
        lda     LF2
        ora     #LF_SBAD
        sta     LF2
FE8A:   lda     LFLAGS
        ora     #LF_RESYNC
        sta     LFLAGS
        lda     #$FF
        sta     TV
FE9:    rts

; EMIT -- the frame's next byte (in order): summed, then to its handler.
; DHN = its index (0: the type).
EMIT:   tax
        clc
        adc     DS1P
        adc     #0
        sta     DS1P
        adc     DS2P
        adc     #0
        sta     DS2P
        txa
        ldy     DHN
        bne     EM1
        sta     DTYP
        inc     DHN
        lda     #0
        sta     DQLEN
        sta     DOFFL           ; (Q: the run's phase)
        sta     GDROP
        rts
EM1:    cpy     #255
        beq     EM2
        inc     DHN
EM2:    ldx     DTYP
        cpx     #CS_PATCH
        bne     EM3
        jmp     QBYTE
EM3:    cpx     #CS_ROOM
        bne     EM4
        jmp     TBYTE
EM4:    cpx     #CS_SCRIPT
        bne     EM5
        jmp     SBYTE
EM5:    cpx     #CS_ERROR
        bne     EM6
        jmp     EBYTE
EM6:    cpx     #CS_TERRAIN
        bne     EM7
        jmp     GBYTE
EM7:    rts                     ; C, Z: nothing to act on before the sums

; FGOOD -- a frame whose sums matched: what it means as a whole.
FGOOD:  lda     DTYP
        cmp     #CS_COMMIT
        bne     FG2
        lda     PEND            ; the phase it brought
        cmp     PHASE
        beq     FG1
        sta     PHASE
        lda     RFLAGS
        ora     #RF_PHASE
        sta     RFLAGS
FG1:    lda     LFLAGS          ; a whole state: the screens may draw
        ora     #LF_GOT
        sta     LFLAGS
        lda     RFLAGS
        ora     #RF_STATE
        sta     RFLAGS
        rts
FG2:    cmp     #CS_SCRIPT
        bne     FG3
        jmp     SDONE
FG3:    cmp     #CS_TERRAIN
        bne     FG4
        lda     MSCR
        cmp     #SN_FIELD
        bne     FG4
        lda     GDROP
        bne     FG4
        lda     GFLG
        and     #G_LAST
        beq     FG4
        lda     GNEW            ; the version is whole
        sta     TV
FG4:    rts
GFLG    EQU     DHDR0+3

; ---------------------------------------------------------------------------
; Q -- runs of off16, len, bytes. DOFFL/DOFFH the offset, DQLEN the run's
; bytes left; the run's phase in DHN's low bits would be awkward, so: a run
; with DQLEN 0 is in its header (DQPH 0 off lo, 1 off hi, 2 len).
QBYTE:  ldx     DQLEN
        bne     QDATA
        ldx     DQPH
        bne     QB1
        sta     DOFFL
        inc     DQPH
        rts
QB1:    dex
        bne     QB2
        sta     DOFFH
        inc     DQPH
        rts
QB2:    sta     DQLEN
        lda     #0
        sta     DQPH
        rts
QDATA:  jsr     SDEST
        dec     DQLEN
        inc     DOFFL
        bne     QD1
        inc     DOFFH
QD1:    rts
DQPH    EQU     DHDR0           ; (the Q run header's phase)

; SDEST -- state byte A at offset DOFFH:DOFFL: where it goes.
SDEST:  ldx     DOFFH
        bne     SDHI            ; 256+: seats 7-9's tail, cash, fuel, inventory
        ldx     DOFFL
        cpx     #OFF_SEATS
        bcs     SDSEAT
; the header: a zero page cell, or nothing (the round: the shop's; the
; arms level: the planes; the settings: the settings screen's)
        ldy     MSCR
        cpy     #SN_SET
        bne     SDH0
        cpx     #OFF_SETTINGS
        bcc     SDH0
        cpx     #OFF_SETTINGS+N_SETTINGS_SKILL
        bcs     SDH0
        sta     MTMP2
        txa
        sec
        sbc     #OFF_SETTINGS
        jmp     HIDPUT
SDH0:   cpx     #OFF_ROUND
        bne     SDH1
        ldy     MSCR
        cpy     #SN_SHOP
        bne     SD9
        ldy     #SHRNDB&$FF
        jmp     SHPUT
SDH1:   cpx     #OFF_SETTINGS+SET_ARMS
        bne     SDH2
        ldy     #ARMSB&$FF
        ldx     #ARMSB>>8
        jmp     PPUT
SDH2:   cpx     #0              ; the phase: pending until the commit (a
        bne     SDH3            ;   frame's bytes land before its sums)
        pha
        lda     #PENDB&$FF
        sta     CBD
        lda     #PENDB>>8
        sta     CBD+1
        pla
        ldy     #FB_POKE
        jmp     FBLIT
SDH3:   ldy     HDST,x
        beq     SD9
        sta     0,y
        lda     HDFL,x          ; and what to redraw
        ora     RFLAGS
        sta     RFLAGS
SD9:    rts
; a seat's byte: seat = (off - 72) / 25, field = the rest
SDSEAT: pha
        txa
        sec
        sbc     #OFF_SEATS
        ldx     #0
        jmp     SDS1
SDHI:   pha                     ; offset 256+ (a high byte of 1)
        lda     DOFFL
        cmp     #OFF_CASH-256
        bcs     SDTAIL
        clc                     ; 256 - 72 = 184 = 7*25 + 9: seat 7, field 9 on
        adc     #9
        ldx     #7
SDS1:   cmp     #25
        bcc     SDS2
        sbc     #25
        inx
        bne     SDS1
SDS2:   stx     MTMP            ; the seat
        tay                     ; the field
        pla
        jmp     SEATF
SDTAIL: sec                     ; cash, fuel, inventory: the inventory's
        sbc     #OFF_INV-256    ;   counts say what I own (SELECT steps
        bcs     SDT1            ;   through it); the shop keeps the counts
        adc     #OFF_INV-OFF_CASH ; and the cash (its hidden rows)
        cmp     #4
        bcs     SDT0
        ldy     MSCR
        cpy     #SN_SHOP
        bne     SDT0
        clc                     ; (cpy set the carry)
        adc     #SHCASHB&$FF
        tay
        pla
        jmp     SHPUT
SDT0:   pla
        rts
SDT1:   ldy     MSCR            ; the shop: the count (the hidden rows)
        cpy     #SN_SHOP
        bne     SDT1A
        sta     MTMP
        tsx                     ; (the count, under the return)
        lda     $0101,x
        sta     MTMP2
        lda     MTMP
        jsr     HIDPUT
        lda     MTMP
SDT1A:  sta     MTMP            ; the item
        pla
        sta     MTMP2           ; its count
        lda     MTMP
        lsr     a
        lsr     a
        lsr     a
        tax                     ; its byte of the mask
        lda     MTMP
        and     #7
        tay
        lda     BIT8,y
        sta     MTMP            ; its bit
        lda     OWNED,x
        ora     MTMP
        ldy     MTMP2           ; a count of 0 clears it
        bne     SDT2
        eor     MTMP
SDT2:   cmp     OWNED,x
        beq     SDT9
        pha
        txa
        clc
        adc     #OWNEDB&$FF
        sta     CBD
        lda     #OWNEDB>>8
        sta     CBD+1
        pla
        ldx     #0
        ldy     #FB_POKE
        jmp     FBLIT
SDT9:   rts
; HIDPUT -- the values' bytes (the settings', the shop's: plane k/12, byte
; SHCNT + k%12): byte k = A is MTMP2; and its rows again
HIDPUT: ldx     #0
HP1:    cmp     #12
        bcc     HP2
        sbc     #12
        inx
        bne     HP1
HP2:    adc     #SHCNT
        sta     CBD
        txa
        lsr     a
        sta     CBD+1
        lda     #0
        ror     a
        ora     CBD
        sta     CBD
        lda     RFLAGS
        ora     #RF_STATE
        sta     RFLAGS
        lda     MTMP2
        ldx     #0
        ldy     #FB_POKE
        jmp     FBLIT
; SHPUT -- the shop's hidden byte Y (plane 4) = A, and its rows again
SHPUT:  ldx     #SHCASHB>>8
        pha
        lda     RFLAGS
        ora     #RF_STATE
        sta     RFLAGS
        pla
; PPUT -- plane byte X:Y = A
PPUT:   sty     CBD
        stx     CBD+1
        ldx     #0
        ldy     #FB_POKE
        jmp     FBLIT

; SEATF -- seat MTMP's field Y is A.
SEATF:  sta     SFV
        ldx     MTMP            ; my seat: my aim and weapon, as the server has them
        cpx     MYSEAT
        bne     SFA9
        cpy     #P_ANGLE
        bne     SFA1
        sta     AIMA
        beq     SFA8
SFA1:   cpy     #P_POWER
        bne     SFA2
        sta     AIMP
        beq     SFA8
SFA2:   cpy     #P_POWER+1
        bne     SFA3
        sta     AIMP+1
        beq     SFA8
SFA3:   cpy     #P_WEAPON
        bne     SFA9
        sta     WEAPON
SFA8:   pha
        lda     RFLAGS
        ora     #RF_HUD
        sta     RFLAGS
        pla
SFA9:   cpx     TURN            ; the shooter's weapon: the HUD's
        bne     SFB9
        cpy     #P_WEAPON
        bne     SFB9
        pha
        lda     #SWPNB&$FF
        sta     CBD
        lda     #SWPNB>>8
        sta     CBD+1
        pla
        pha
        ldx     #0
        ldy     #FB_POKE
        jsr     FBLIT
        lda     RFLAGS
        ora     #RF_HUD
        sta     RFLAGS
        pla
        ldx     MTMP
        ldy     #P_WEAPON
SFB9:   cpy     #P_NAME+8
        bcs     SF1
        jmp     NAMEB1          ; a name byte
SF1:    ldx     MTMP
        cpy     #P_FLAGS        ; the flags: alive into TX's bit 7 (when it
        bne     SF2             ;   changes: a whole state sends it again)
        cpx     MYSEAT          ; (mine whole: MYFL, the defence window's
        bne     SF1M            ;   and the shop's)
        cmp     MYFL
        beq     SF1M
        pha
        lda     #MYFLB&$FF
        sta     CBD
        lda     #MYFLB>>8
        sta     CBD+1
        pla
        pha
        ldx     #0
        ldy     #FB_POKE
        jsr     FBLIT
        lda     RFLAGS
        ora     #RF_HUD|RF_STATE
        sta     RFLAGS
        pla
        ldx     MTMP
SF1M:   and     #PF_ALIVE
        beq     SF1A
        lda     #TX_ALIVE
SF1A:   sta     MTMP2
        lda     TX,x
        and     #$7F
        ora     MTMP2
        cmp     TX,x
        beq     SF9B
        ldy     #0              ; (table 0: TX)
        jsr     SFPUT
        lda     RFLAGS
        ora     #RF_SEATS|RF_JOBS
        sta     RFLAGS
        rts
SF2:    cpy     #P_X            ; x: under 40, TX's bit 7 kept (bit 6, the
        bne     SF2B            ;   mark, only if x is as it was: a whole
        sta     MTMP2           ;   state sends every x again)
        lda     TX,x
        and     #$3F
        cmp     MTMP2
        bne     SF2A
        rts
SF2A:   lda     TX,x            ; a mark at the old x goes first (or it
        and     #GMARK          ;   would float there: a tank driven on
        beq     SF2N            ;   fuel, an x a whole state corrects)
        jmp     SFGONE
SF2N:   lda     TX,x
        and     #TX_ALIVE
        ora     MTMP2
        ldy     #0
        jsr     SFPUT
        lda     RFLAGS
        ora     #RF_JOBS
        sta     RFLAGS
        rts
SF2B:   cpy     #P_WINS         ; wins: the results' seat rows
        bne     SF2C
        ldy     MSCR
        cpy     #SN_RESULT
        bne     SF9B
        ldy     #'0'-1          ; (two digits: under 100)
SFW1:   iny
        sec
        sbc     #10
        bcs     SFW1
        adc     #'0'+10
        sta     MTMP2           ; the units
        tya
        pha                     ; the tens
        lda     MTMP            ; seat MTMP's row, column WINSC (the stack
        clc                     ;   is at its deepest here: one byte past
        adc     #SEATRR         ;   its 8, as deep as names go; FBLIT
        tax                     ;   spends MTMP, so the place is found once)
        lda     #WINSC
        jsr     K36AT
        pla
        jsr     WCELL
        inc     CBD             ; the next column (FBLIT keeps CBD)
        bne     SFW2
        inc     CBD+1
SFW2:   lda     MTMP2
WCELL:  ldx     #0
        ldy     #FB_TCELL
        jmp     FBLIT
SF9B:   rts
SF2C:   cpy     #P_Y            ; y as it was: nothing (the mark stays)
        bne     SF3
        cmp     TY,x
        bne     SF3
        rts
SF3:    lda     SFDST,y         ; another table, or nothing
        beq     SF9
        pha                     ; what to redraw: the shooter's energy or
        tay                     ;   angle, the HUD (player 0 follows TA
        lda     #RF_HUD         ;   itself); anyone else's place or angle,
        cpx     TURN            ;   player 1's jobs
        beq     SF3A
        lda     SFRF,y
SF3A:   ora     RFLAGS
        sta     RFLAGS
        pla
        tay
        lda     SFV             ; (SEATF's A was saved there)
        jmp     SFPUT
SF9:    rts
; SFPUT -- table Y's byte for seat MTMP = A (a POKE).
SFPUT:  pha
        lda     TBLL,y
        clc
        adc     MTMP
        sta     CBD
        lda     TBLH,y
        adc     #0
        sta     CBD+1
        pla
        ldx     #0
        ldy     #FB_POKE
        jmp     FBLIT
SFV     EQU     DHDR0+5

; SFGONE -- seat X's mark (TX bit 6: two rows over its surface, one column)
; taken off at its old x, then SF2N writes the new x (MTMP2). The jobs bank's
; MKOFF, inline: SEATF is three calls deep, so FBLIT's JSR fills the stack.
GMARK   EQU     $40
GMP     EQU     POOL+0          ; 2: the mark's plane
GMY     EQU     POOL+2          ; its row
GMN     EQU     POOL+3          ; rows left
GMM     EQU     POOL+4          ; the column's bit, inverted
GMS     EQU     POOL+5          ; the seat, the new x (FBLIT spends MTMP)
GMX     EQU     POOL+6
SFGONE: stx     GMS
        lda     MTMP2
        sta     GMX
        lda     TY,x            ; its rows: the surface - 2 and - 1
        cmp     #FROWS+1
        bcs     SFG8
        sbc     #1              ; (carry clear: TY - 2)
        bcc     SFG8
        sta     GMY
        lda     TX,x            ; its column: the left half's plane and bit,
        and     #$3F            ;   3 planes on for the right half
        ldy     #0
        cmp     #20
        bcc     SFG0
        sbc     #20
        ldy     #3
SFG0:   tax
        tya
        clc
        adc     GMREG,x         ; the plane's address
        lsr     a
        ora     #FNTEXT>>8
        sta     GMP+1
        lda     #0
        ror     a
        sta     GMP
        lda     GMMSK,x
        eor     #$FF
        sta     GMM
        lda     #2
        sta     GMN
SFG1:   ldy     GMY
        lda     (GMP),y
        and     GMM
        pha
        tya
        clc
        adc     GMP
        sta     CBD
        lda     GMP+1
        and     #$07            ; (the planes' high byte: $18-$1A -> 0-2)
        sta     CBD+1
        pla
        ldx     #0
        ldy     #FB_POKE
        jsr     FBLIT
        inc     GMY
        dec     GMN
        bne     SFG1
SFG8:   ldx     GMS
        stx     MTMP
        lda     GMX
        sta     MTMP2
        jmp     SF2N

; NAMEB1 -- a name byte (Y = its index): the names store (PB_NAMES, seat x
; 8 + index) when it comes in order (a whole state: the length says), and the
; waiting room's or the results' seat row (a TCELL: row SEATRW / SEATRR +
; seat, column NAMEC + index).
NAMEB1: pha
        sty     MTMP2
        lda     MTMP            ; seat * 8 + index
        asl     a
        asl     a
        asl     a
        ora     MTMP2
        bne     NM1
        ldx     #PB_NAMES       ; seat 0's first byte: a new store
        stx     FNRSEL+FH_PATHO
        ldx     #FP_RST
        stx     FNRSEL+FH_PATHO
NM1:    ldx     #PB_NAMES
        stx     FNRSEL+FH_PATHO
        cmp     FNPLNL          ; in order?
        bne     NM2
        pla
        pha
        sta     FNRSEL+FH_PATHC
NM2:    pla
        ldy     #SEATRW         ; the waiting room's seat rows, the results'
        ldx     MSCR
        cpx     #SN_WAIT
        beq     NB0
        ldy     #SEATRR
        cpx     #SN_RESULT
        bne     NB9
NB0:    cmp     #0
        bne     NB1
        lda     #' '
NB1:    pha
        tya
        clc
        adc     MTMP
        tax
        lda     MTMP2
        clc
        adc     #NAMEC
        jsr     K36AT
        pla
        ldx     #0
        ldy     #FB_TCELL
        jmp     FBLIT
NB9:    rts

; ---------------------------------------------------------------------------
; T -- a room: index, count, record (id 8, name 12, seated, seats, playing,
; round). The room list's row ROOMR0 + index shows its name; the cursor's
; row leaves its id in ROOM (the planes, the HELLO's).
TBYTE:  cpy     #1
        bne     TB1
        sta     TIDX            ; (DHN was 1: the index)
        rts
TB1:    cpy     #2
        bne     TB2
        sta     TCNT
        rts
TB2:    ldx     MSCR
        cpx     #SN_ROOMS
        bne     TB9
        pha
        tya
        sec
        sbc     #3              ; the record's byte
        cmp     #8
        bcs     TB3
        ldx     TIDX            ; an id byte: the cursor's row keeps it
        cpx     MSEL
        bne     TB8
        clc                     ; ROOM + the byte (plane 2, 120+)
        adc     #ROOMB&$FF
        sta     CBD
        lda     #ROOMB>>8
        sta     CBD+1
        pla
        ldx     #0
        ldy     #FB_POKE
        jmp     FBLIT
TB3:    cmp     #20
        bcs     TB8
        sec
        sbc     #8-NAMEC        ; a name byte: row ROOMR0 + index, column
        ldx     TIDX            ;   NAMEC + byte
        cpx     #ROOMN
        bcs     TB8
        inx                     ; (ROOMR0)
        inx
        jsr     K36AT
        pla
        bne     TB4
        lda     #' '
TB4:    ldx     #0
        ldy     #FB_TCELL
        jmp     FBLIT
TB8:    pla
TB9:    rts
; K36AT -- CBD = row X x 36 + column A: a cell of the 36-column kernel (rows
; 8 up are past 255). Uses Y.
K36AT:  ldy     #0
        cpx     #8
        bcc     KA1
        iny
KA1:    clc
        adc     ROW36,x
        bcc     KA2
        iny
KA2:    sta     CBD
        sty     CBD+1
        rts
        IF      ROOMR0 <> 2
        ERROR   "TB3 steps two rows down for ROOMR0"
        ENDIF
TIDX    EQU     DHDR0+1
TCNT    EQU     DHDR0+2

; ---------------------------------------------------------------------------
; E -- an error: the code.
EBYTE:  sta     EERR
        lda     RFLAGS
        ora     #RF_ERROR
        sta     RFLAGS
        rts
EERR    EQU     DHDR0+3

; G -- terrain: base tv, new tv, flags, x16, column entries. In the field
; (else dropped: the field is fetched whole on entering it) the entries go
; into PB_TERR and the terrain request grows by each whole one (TEND); the
; units land them. A base that is not our version (and not FF, the whole
; field) asks for the whole field again.
GBYTE:  ldx     MSCR
        cpx     #SN_FIELD
        beq     GB0
        ldx     #$FF            ; off the field: what it shows is gone
        stx     TV
        rts
GB0:    ldx     GDROP
        bne     GB9
        cpy     #1
        bne     GB2
        cmp     #$FF            ; the base
        beq     GB9
        cmp     TV
        beq     GB9
        ldx     TV              ; (the whole field asked for already: a diff
        inx                     ;   still on its way from before the R --
        beq     GBOLD           ;   dropped, no second R)
GBBAD:  lda     #1              ; not ours: the whole field again
        sta     GDROP
        lda     LFLAGS
        ora     #LF_RESYNC
        sta     LFLAGS
        lda     #$FF
        sta     TV
GB9:    rts
GBOLD:  lda     #1
        sta     GDROP
        rts
GB2:    cpy     #2
        bne     GB3
        sta     GNEW
        rts
GB3:    cpy     #3
        bne     GB3A
        sta     GFLG
        rts
GB3A:   cpy     #4
        bne     GB4
        sta     GX              ; (x's high byte: always 0 here)
        rts
GB4:    cpy     #6
        bcs     GB6
        cpy     #5
        bne     GB9
        lda     TCOL            ; the first column: a request waiting?
        cmp     TEND
        bcc     GB5
        lda     #PB_TERR        ; none: a new one (PB_SAVE's buffer: what a
        sta     FNRSEL+FH_PATHO ;   segment left there goes)
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        lda     LF2
        and     #(~LF_SAVED)&$FF
        sta     LF2
        lda     #0
        sta     TCUR
        sta     TROW
        sta     GENT
        lda     #$FF
        sta     TWIN
        lda     #PB_TERR
        sta     TBUF
        lda     GX
        sta     TCOL
        sta     TEND
        rts
GB5:    lda     GX              ; one waits: this one must follow it
        cmp     TEND
        bne     GBBAD
        rts
GB6:    pha                     ; an entry byte: into PB_TERR (the window may
        lda     #$FF            ;   hold what was there before it: stale)
        sta     TWIN
        lda     #PB_TERR
        sta     FNRSEL+FH_PATHO
        pla
        sta     FNRSEL+FH_PATHC
        ldx     GENT            ; the entry's bytes left (0: its first)
        bne     GB7
        cmp     #$F1
        bcc     GB8             ; one byte: whole
        and     #$0F
        asl     a
        sta     GENT
        rts
GB7:    dec     GENT
        bne     GB9
GB8:    inc     TEND            ; a whole column more
        rts
GDROP   EQU     DHDR0+4
GNEW    EQU     DHDR0+5
GX      EQU     DHDR0+6
GENT    EQU     DHDR0+7

; S -- a segment's frame: sid, seg, flags, off16, data. Its data goes into
; PB_SCRIPT as it comes (off16 0: a new segment; else it must follow what
; the buffer holds, or the segment is bad until the server sends it again
; from its start: R). A whole segment (S_LAST_FRAME, sums good, nothing
; lost) goes to the player (LF_PNEW) and the link holds until its D.
SBYTE:  cpy     #6
        bcs     SB6
        cpy     #1
        bne     SB1
        sta     SSID
        rts
SB1:    cpy     #2
        bne     SB2
        sta     SSEG
        rts
SB2:    cpy     #3
        bne     SB3
        sta     SFLAGS
        rts
SB3:    cpy     #4
        bne     SB4
        sta     SOFFL
        rts
SB4:    sta     SOFFH           ; off16 complete
        ldx     #PB_SCRIPT
        stx     FNRSEL+FH_PATHO
        ldx     #0
        stx     SOK
        ora     SOFFL
        bne     SB5
        lda     #FP_RST         ; 0: a new segment
        sta     FNRSEL+FH_PATHO
        lda     SSID
        sta     DSID
        lda     SSEG
        sta     DSEG
        lda     LF2
        and     #(~LF_SBAD)&$FF
        sta     LF2
        inc     SOK
        rts
SB5:    lda     LF2             ; it must follow
        and     #LF_SBAD
        bne     SB9
        lda     SSID
        cmp     DSID
        bne     SBBAD
        lda     SSEG
        cmp     DSEG
        bne     SBBAD
        lda     SOFFL
        cmp     FNPLNL
        bne     SBBAD
        lda     FNPLNH
        cmp     SOFFH
        bne     SBBAD
        inc     SOK
        rts
SBBAD:  lda     LF2             ; a frame of it lost: all of it again
        ora     #LF_SBAD
        sta     LF2
        lda     LFLAGS
        ora     #LF_RESYNC
        sta     LFLAGS
SB9:    rts
SB6:    ldx     SOK             ; data
        beq     SB9
        ldx     #PB_SCRIPT
        stx     FNRSEL+FH_PATHO
        sta     FNRSEL+FH_PATHC
        rts
SSID    EQU     DHDR0+1
SSEG    EQU     DHDR0+2
SFLAGS  EQU     DHDR0+4
SOFFL   EQU     DHDR0+5
SOFFH   EQU     DHDR0+6
SOK     EQU     DHDR0+7
SDONE:  lda     SFLAGS
        and     #S_LAST_FRAME
        beq     SDN9
        lda     SOK
        beq     SDN9
        lda     LF2
        and     #LF_SBAD
        bne     SDN9
        lda     LF2             ; whole: play it (the link holds till its D)
        and     #(~LF_LSEG)&$FF
        ora     #LF_PNEW
        sta     LF2
        lda     SFLAGS
        and     #S_LAST_SEG
        beq     SDN1
        lda     LF2
        ora     #LF_LSEG
        sta     LF2
SDN1:   lda     LFLAGS
        ora     #LF_HOLD
        sta     LFLAGS
SDN9:   rts

        INCLUDE "blit.inc"
; a left-half column's plane and bit (the jobs bank's MKREG/MKMSK)
GMREG:  db      0,0,0,0, 1,1,1,1,1,1,1,1, 2,2,2,2,2,2,2,2
GMMSK:  db      $10,$20,$40,$80, $80,$40,$20,$10,$08,$04,$02,$01, $01,$02,$04,$08,$10,$20,$40,$80

DSTART:
; the header offsets 0-71: the zero page cell each goes to (0: none), and
; what to redraw when it changes
HDST:   DB      PHASE,0,0,HOST,TURN,TIMER,0,0,WINDL,WINDH,0,SKY,0,0,0,0,0,RESULT,MYSEAT
        REPT    72-19
        DB      0
        ENDM
HDFL:   DB      RF_PHASE,0,0,RF_SEATS,RF_SEATS|RF_JOBS|RF_HUD,RF_TIMER,0,0,RF_HUD,RF_HUD,0,0,0,0,0,0,0,0,RF_SEATS
        REPT    72-19
        DB      0
        ENDM
; a seat's fields 0-24: the plane table each goes to (TBLL/TBLH index; 0 none:
; x and the flags are TX's, handled first)
SFDST:  DB      0,0,0,0,0,0,0,0, 0,0,0, 1,0,0, 3,0,0, 0,0, 2, 0, 0, 0,0,0
TBLL:   DB      TXB&$FF,TENB&$FF,TYB&$FF,TAB&$FF
SFRF:   DB      RF_JOBS,0,RF_JOBS,RF_JOBS
TBLH:   DB      TXB>>8,TENB>>8,TYB>>8,TAB>>8
ROW36:  DB      0,36,72,108,144,180,216,252,32,68,104,140,176,212
BIT8:   DB      1,2,4,8,16,32,64,128
        END
