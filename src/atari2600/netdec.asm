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
DECODE: lda     LFLAGS
        and     #LF_HOLD        ; a segment plays: its frames are done with
        bne     DC9
DC1:    lda     RLEFT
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
FE8:    lda     LFLAGS          ; a bad frame: the whole state again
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
        lda     LFLAGS          ; a whole state: the screens may draw
        ora     #LF_GOT
        sta     LFLAGS
        lda     RFLAGS
        ora     #RF_STATE
        sta     RFLAGS
        rts
FG2:    cmp     #CS_SCRIPT
        bne     FG3
        jmp     SDONE
FG3:    rts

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
; the header: a zero page cell, or nothing
        ldy     HDST,x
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
SDTAIL: pla                     ; cash, fuel, inventory: the shop's (M4)
        rts

; SEATF -- seat MTMP's field Y is A.
SEATF:  sta     SFV
        cpy     #P_NAME+8
        bcs     SF1
        jmp     NAMEB1          ; a name byte
SF1:    ldx     MTMP
        cpy     #P_FLAGS        ; the flags: alive into TX's bit 7
        bne     SF2
        and     #PF_ALIVE
        beq     SF1A
        lda     #TX_ALIVE
SF1A:   sta     MTMP2
        lda     TX,x
        and     #$7F
        ora     MTMP2
        ldy     #0              ; (table 0: TX)
        jsr     SFPUT
        lda     RFLAGS
        ora     #RF_SEATS
        sta     RFLAGS
        rts
SF2:    cpy     #P_X            ; x: under 40, TX's bit 7 kept
        bne     SF3
        sta     MTMP2
        lda     TX,x
        and     #TX_ALIVE
        ora     MTMP2
        ldy     #0
        jmp     SFPUT
SF3:    lda     SFDST,y         ; another table, or nothing
        beq     SF9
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

; NAMEB1 -- a name byte (Y = its index): the waiting room's seat row shows it
; (a TCELL: row 3 + seat, column 2 + index). (M2: the name store too.)
NAMEB1: ldx     MSCR
        cpx     #SN_WAIT
        bne     NB9
        cmp     #0
        bne     NB1
        lda     #' '
NB1:    pha
        ldx     MTMP
        lda     ROW12+3,x
        sty     MTMP2
        clc
        adc     MTMP2
        adc     #2
        sta     CBD
        lda     #0
        sta     CBD+1
        pla
        ldx     #0
        ldy     #FB_TCELL
        jmp     FBLIT
NB9:    rts

; ---------------------------------------------------------------------------
; T -- a room: index, count, record (id 8, name 12, seated, seats, playing,
; round). The room list's row 3 + index shows its name; the cursor's row
; leaves its id in ROOM (the planes, the HELLO's).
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
        sbc     #8              ; a name byte: row 3 + index, column 0 + byte
        ldx     TIDX
        cpx     #ROOMROWS
        bcs     TB8
        clc
        adc     ROW12+3,x
        sta     CBD
        lda     #0
        sta     CBD+1
        pla
        bne     TB4
        lda     #' '
TB4:    ldx     #0
        ldy     #FB_TCELL
        jmp     FBLIT
TB8:    pla
TB9:    rts
ROOMROWS EQU    10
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

; G -- terrain: dropped until the field (M2).
GBYTE:  rts

; S -- a segment's frame: sid, seg, flags, off16, data. M1 does not play
; scripts: a segment's last frame is acked at once (D).
SBYTE:  cpy     #1
        bne     SB1
        sta     DSID
        rts
SB1:    cpy     #2
        bne     SB2
        sta     DSEG
        rts
SB2:    cpy     #3
        bne     SB9
        sta     SFLAGS
SB9:    rts
SFLAGS  EQU     DHDR0+4
SDONE:  lda     SFLAGS
        and     #S_LAST_FRAME
        beq     SDN9
        lda     LF2             ; (M3: the player plays it first)
        ora     #LF_DONE
        sta     LF2
SDN9:   rts

        INCLUDE "blit.inc"

DSTART:
; the header offsets 0-71: the zero page cell each goes to (0: none), and
; what to redraw when it changes
HDST:   DB      PHASE,0,0,HOST,TURN,TIMER,0,0,WINDL,WINDH,0,SKY,0,0,0,0,0,RESULT,MYSEAT
        REPT    72-19
        DB      0
        ENDM
HDFL:   DB      RF_PHASE,0,0,RF_SEATS,RF_SEATS,RF_TIMER,0,0,0,0,0,0,0,0,0,0,0,0,RF_SEATS
        REPT    72-19
        DB      0
        ENDM
; a seat's fields 0-24: the plane table each goes to (TBLL/TBLH index; 0 none:
; x and the flags are TX's, handled first)
SFDST:  DB      0,0,0,0,0,0,0,0, 0,0,0, 1,0,0, 3,0,0, 0,0, 2, 0, 0, 0,0,0
TBLL:   DB      TXB&$FF,TENB&$FF,TYB&$FF,TAB&$FF
TBLH:   DB      TXB>>8,TENB>>8,TYB>>8,TAB>>8
ROW12:  DB      0,12,24,36,48,60,72,84,96,108,120,132,144,156,168,180,192
        END
