; terrain.asm -- bank 2: TERRAIN column entries into the field's planes.
;
; A request: columns TCOL..TEND-1, their entries (docs/PROTOCOL.md: 00-EF
; dirt from that row down, F0 none, F0+n n pairs of top/end) one after
; another in path buffer TBUF from offset TCUR. The console reads a path
; buffer only through the planes: a 26-byte WINDOW (plane 0, bytes 102-127)
; that a PATHPOKE refills.
;
; A PASS is one PF register (one plane): its columns' boundaries become
; row-sorted toggles (EVR/EVM, at most NEV), then rows YST..YSTOP-1 are
; streamed into PB_STAGE -- the old byte's other bits (KEEP) or'd with the
; pass's columns that are dirt (RUN) -- and one PATHPOKE lands them. Every
; blit is waited for (FBLIT) before the next mailbox store: the cart runs a
; blit later and reads its parameters, path_sel and path bytes THEN.
;
; Column x is plane COLREG[x], mask COLMSK[x]: PF0 bits 4-7, PF1 7..0, PF2
; 0..7, per half. Planes 0 and 3 keep their low nibble (player 1's sprite
; plane): their masks never touch it, so KEEP always holds it.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "fieldsyms.inc"
        INCLUDE "proto.inc"

P1H     EQU     3               ; a tank's rows

        ORG     $1000
TENTRY: lda     MENT
        cmp     #ENJOBS
        bne     TE1
        jmp     VBHOP
TE1:    cmp     #ENLOAD
        bne     TE2
        jmp     LDHOP
TE2:    cmp     #ENTALL
        bne     TBACK
        sta     MARKT           ; (the harness's start mark)
TE3:    jsr     TPASS           ; every pass of the request, now
        lda     TCOL
        cmp     TEND
        bcc     TE3
        sta     MARKT+1         ; (and its end mark)
TBACK:  lda     MRET            ; hand back: MRET = bank << 4 | entry
        and     #$0F
        sta     MENT
        lda     MRET
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        jmp     MGOTO

MARKT   EQU     $2D             ; unused TIA addresses: stores the harness taps
PASSCOST EQU    48              ; ticks a pass may take (and the trip home)

; VBHOP -- the vblank's hop: the objects and the kernel's cells, then back.
VBHOP:  jsr     FSETUP
        jmp     TBACK

; LDHOP -- a blank picture's work: player 1's jobs if the tanks changed, the
; terrain request's passes while the picture lasts; the field is in when
; its version is and no request waits.
LDHOP:  lda     RFLAGS
        and     #RF_JOBS
        beq     LD1
        jsr     BUILDJOBS
        lda     RFLAGS
        and     #(~RF_JOBS)&$FF
        sta     RFLAGS
LD1:    lda     TCOL            ; a request waits?
        cmp     TEND
        bcs     LD2
        bit     TIMINT
        bmi     LD9
        lda     INTIM
        cmp     #PASSCOST
        bcc     LD9
        jsr     TPASS
        jmp     LD1
LD2:    lda     TV              ; the field is in: show it
        cmp     #$FF
        beq     LD9
        lda     LFLAGS
        and     #LF_GOT
        beq     LD9
        lda     RFLAGS
        and     #(~RF_LOAD)&$FF
        sta     RFLAGS
LD9:    jmp     TBACK

; ---------------------------------------------------------------- TPASS
; One pass of the request (TCOL < TEND): one PF register's columns, as many
; as its toggles allow, or one long column in chunks. (No JSR below this:
; the stack is 8 bytes and GETB -> PEEKB -> FBLIT is 6 of them.)
TPASS:  ldx     TCOL
        lda     COLREG,x
        sta     TPL
        lda     #0
        sta     EVN
        sta     TMSK
        sta     YST
        lda     #FROWS
        sta     YSTOP
; the pass's next column: same register, not past the end
TR2:    lda     TCOL
        cmp     TEND
        bcs     TREMIT
        tax
        lda     COLREG,x
        cmp     TPL
        bne     TREMIT
        lda     COLMSK,x
        sta     TM
        jsr     PEEKB
        cmp     #$F0
        bcc     TRS             ; dirt from a row down: one toggle
        beq     TRE             ; no dirt
        and     #$0F            ; n pairs: 2n toggles
        asl     a
        clc
        adc     EVN
        cmp     #NEV+1
        bcc     TRP
        lda     EVN             ; no room: land the pass, this column next
        bne     TREMIT
        jmp     TRBIG           ; ...or, alone, in chunks
TRS:    lda     EVN
        cmp     #NEV
        bcs     TREMIT
        jsr     GETB
        cmp     #FROWS
        bcs     TRN
        jsr     ADDEV
        jmp     TRN
TRE:    jsr     GETB
        jmp     TRN
TRP:    jsr     GETB
        and     #$0F
        sta     TPN
TRP1:   jsr     GETB
        jsr     ADDEV           ; (a top is always < FROWS)
        jsr     GETB
        cmp     #FROWS
        bcs     TRP2
        jsr     ADDEV
TRP2:   dec     TPN
        bne     TRP1
TRN:    lda     TMSK
        ora     TM
        sta     TMSK
        inc     TCOL
        jmp     TR2
TREMIT: lda     TMSK
        eor     #$FF
        sta     KEEP
        jmp     EMIT            ; (its blit returns from TPASS)

; TRBIG -- a column with more toggles than a pass holds, alone, in chunks
; of NEV/2 pairs: chunk c writes rows from the last chunk's end (outside
; dirt: a chunk ends on an end) to its own last end (the last: to FROWS).
TRBIG:  jsr     GETB
        and     #$0F
        sta     TPN
        lda     TM
        sta     TMSK
        eor     #$FF
        sta     KEEP
TRB1:   lda     #0
        sta     EVN
        lda     #NEV/2
        sta     TPC
TRB2:   jsr     GETB
        jsr     ADDEV
        jsr     GETB
        sta     TLAST
        cmp     #FROWS
        bcs     TRB3
        jsr     ADDEV
TRB3:   dec     TPN
        beq     TRB4
        dec     TPC
        bne     TRB2
        lda     TLAST
        sta     YSTOP
        jsr     EMIT
        lda     YSTOP
        sta     YST
        jmp     TRB1
TRB4:   lda     #FROWS
        sta     YSTOP
        inc     TCOL
        jmp     EMIT

; ---------------------------------------------------------------- EMIT
; Rows YST..YSTOP-1 of plane TPL: (old & KEEP) | RUN, RUN toggled at each
; event, streamed into PB_STAGE; then one PATHPOKE. X = the event index.
EMIT:   lda     #PB_STAGE
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        lda     TPL
        lsr     a
        ora     #FNTEXT>>8
        sta     PP+1
        lda     #0
        ror     a
        sta     PP
        sta     CBD             ; (the blit's destination, low: plane * 128)
        lda     #0
        sta     RUN
        tax
        ldy     YST
EM1:    cpx     EVN
        bcc     EM2
        lda     YSTOP
        bne     EM3
EM2:    lda     EVR,x
EM3:    sta     NEXTR
        cpy     NEXTR
        beq     EM5
        lda     KEEP
        beq     EMF
EM4:    lda     (PP),y          ; 5   the plane's byte, its other columns kept
        and     KEEP            ; 3
        ora     RUN             ; 3
        sta     FNRSEL+FH_PATHC ; 4
        iny                     ; 2
        cpy     NEXTR           ; 3
        bne     EM4             ; 3: 23 a row
        beq     EM5
EMF:    lda     RUN             ;     nothing kept: the run alone
EMF1:   sta     FNRSEL+FH_PATHC ; 4
        iny                     ; 2
        cpy     NEXTR           ; 3
        bne     EMF1            ; 3: 12 a row
EM5:    cpy     YSTOP
        bcs     EM6
        lda     RUN             ; the event at this row
        eor     EVM,x
        sta     RUN
        inx
        jmp     EM1
EM6:    lda     TPL             ; PATHPOKE path[0..) -> plane TPL, row YST
        lsr     a
        sta     CBD+1
        lda     CBD
        ora     YST
        sta     CBD
        sec
        lda     YSTOP
        sbc     YST
        sta     CBC
        lda     #0
        tax
        ldy     #FB_PPOKE
        jmp     FBLIT

; ---------------------------------------------------------------- ADDEV
; A toggle of TM at row A, kept row-sorted; one at the same row merges.
ADDEV:  sta     NEXTR
        ldx     #0
AE1:    cpx     EVN
        beq     AE4
        lda     EVR,x
        cmp     NEXTR
        beq     AE3
        bcs     AE4
        inx
        bne     AE1
AE3:    lda     EVM,x
        eor     TM
        sta     EVM,x
        rts
AE4:    ldy     EVN             ; open a slot at X: move X..EVN-1 up one
AE5:    sty     MTMP2           ; (compare Y with X)
        cpx     MTMP2
        beq     AE6
        dey
        lda     EVR,y
        sta     EVR+1,y
        lda     EVM,y
        sta     EVM+1,y
        jmp     AE5
AE6:    lda     NEXTR
        sta     EVR,x
        lda     TM
        sta     EVM,x
        inc     EVN
        rts

; ---------------------------------------------------------------- bytes
; GETB / PEEKB -- the entry byte at TCUR (and GETB moves on). X and Y are
; not kept: no caller needs them (and the stack has no room to save them).
GETB:   jsr     PEEKB
        inc     TCUR
        rts
PEEKB:  lda     TCUR
        cmp     TWIN
        bcc     PK2             ; before the window
        sec
        sbc     TWIN
        cmp     #WINLEN
        bcs     PK2             ; past it
PK1:    tax
        lda     WIN,x
        rts
PK2:    lda     TBUF            ; refill: path[TCUR..] -> the window
        sta     FNRSEL+FH_PATHO
        lda     #WINB
        sta     CBD
        lda     #0
        sta     CBD+1
        lda     #WINLEN
        sta     CBC
        lda     TCUR
        sta     TWIN
        ldx     #0
        ldy     #FB_PPOKE
        jsr     FBLIT
        lda     #0
        beq     PK1


; ---------------------------------------------------------------- FSETUP
; The objects for this frame and the kernel's cells (the field's vblank).
; Player 0 is the shooter (TURN); player 1 this frame's list of the others.
FSETUP: lda     #0
        sta     CTRLPF
        sta     REFP1
        sta     VDELP1
        sta     GRP0
        sta     GRP1
        lda     #$10            ; missile 0 two clocks wide, player 0 single
        sta     NUSIZ0
        lda     #$15            ; missile 1 two clocks, player 1 double width
        sta     NUSIZ1
        lda     #1
        sta     VDELP0
        lda     SKY
        and     #7
        tax
        lda     SKYCOL,x
        sta     COLUBK
        lda     DIRTCOL,x
        sta     COLUPF
        lda     #$FF            ; the shells (M3: the player's tracks)
        sta     S0Y
        sta     S1Y
        lda     #0
        sta     M0X
        sta     M1X
        jsr     P0CELLS
; this frame's list of player 1 jobs: even frames from 0 (its graphics in
; plane 0's low nibble), odd frames from JLIST (plane 3's)
        lda     MFRAME
        and     #1
        tax                     ; 0 / 1: the parity
        beq     FS1
        lda     MT3
        ldy     #JLIST
        bne     FS2
FS1:    lda     MT0
        ldy     #0
FS2:    and     #$0F
        sta     P1ROW0          ; player 1's row 0 (the kernel's X)
        lda     NPLO,x
        sta     NPTR
        lda     NPHI,x
        sta     NPTR+1
        lda     SCOL,y          ; job 0: its colour now, its place below
        sta     COLUP1
        lda     JX0,x
        sta     MTMP
        iny
        sty     JOBI
        lda     SROW,y
        sta     NEXTEV
        lda     SVL,y
        sta     VARPTR
        lda     SVH,y
        sta     VARPTR+1
        lda     SHM,y
        pha                     ; HMP1 for the first seam, after the HMOVE
; player 0: the padded shape - its top + 1 (VDELP0 shows a row late), or
; the zeros before the first shape when there is no shooter
        ldx     P0SH
        bmi     FS3
        sec
        lda     P0SL,x
        sbc     P0TOP
        sta     P0PTR
        lda     P0SHI,x
        sbc     #0
        sta     P0PTR+1
        inc     P0PTR
        bne     FS4
        inc     P0PTR+1
        bne     FS4
FS3:    lda     #P0SHP&$FF
        sta     P0PTR
        lda     #P0SHP>>8
        sta     P0PTR+1
FS4:
; the objects: a line each (POSAT), then the HMOVE
        lda     P0X
        ldx     #0
        jsr     POSAT
        lda     MTMP
        ldx     #1
        jsr     POSAT
        lda     M0X
        ldx     #2
        jsr     POSAT
        lda     M1X
        ldx     #3
        jsr     POSAT
        sta     WSYNC
        sta     HMOVE
        ldx     #8              ; HMxx stay put for 24 cycles after an HMOVE
FS5:    dex
        bne     FS5
        lda     #$80            ; every late HMOVE (the seams) leaves these be
        sta     HMP0
        sta     HMM0
        sta     HMM1
        sta     HMBL
        pla
        sta     HMP1
        rts

; P0CELLS -- the shooter (TURN): P0X, P0TOP, P0SH ($FF: none), REFP0, COLUP0.
P0CELLS: ldx    TURN
        cpx     #10
        bcs     P0OFF
        lda     PHASE           ; only while someone aims or shoots
        cmp     #PH_DEFENSE
        bcc     P0OFF
        cmp     #PH_ROUNDEND
        bcs     P0OFF
        lda     TX,x
        bpl     P0OFF           ; dead
        and     #$7F
        jsr     CLOCK
        sta     P0X
        lda     TY,x
        sec
        sbc     #P1H
        bcs     P0C1
        lda     #0
P0C1:   sta     P0TOP
        lda     SEATCOL,x
        sta     COLUP0
        lda     TA,x            ; my own turn: the aim I am making
        cpx     MYSEAT
        bne     P0C2
        lda     AIMA
P0C2:   ldy     #0
        cmp     #91
        bcc     P0C3
        eor     #$FF            ; 180 - a, facing left
        sec
        adc     #180
        ldy     #8
P0C3:   sty     REFP0
        ldy     #0
        cmp     #30
        bcc     P0C4
        iny
        cmp     #70
        bcc     P0C4
        iny
P0C4:   sty     P0SH
        rts
P0OFF:  lda     #$FF
        sta     P0SH
        lda     #0
        sta     P0X
        rts

; CLOCK -- column A -> a tank's left colour clock: 4x - 2, kept in 0-151.
CLOCK:  asl     a
        asl     a
        sec
        sbc     #2
        bcs     CL1
        lda     #0
CL1:    cmp     #152
        bcc     CL2
        lda     #151
CL2:    rts

; ---------------------------------------------------------------- BUILDJOBS
; Player 1's jobs from the seat tables: the others (alive, not the shooter)
; by their top row; each into list A (even frames) if no tank of A is within
; 6 rows (3 of tank, 3 of seam), else B; then into the other list too where
; it fits (so only tanks that share rows take turns). Then each list's job
; tables and its sprite plane. A blank picture's work (RF_JOBS).
JN      EQU     POOL+0
JS      EQU     POOL+1          ; 9: the seats, by top
JL      EQU     POOL+10         ; 9: their lists (1 A, 2 B, 3 both)
BJT     EQU     POOL+19         ; scratch
BJK     EQU     POOL+20
BJN     EQU     POOL+21
BJY     EQU     POOL+22
BJL     EQU     POOL+23         ; 2: the last top in A, in B (pass 1)
BUILDJOBS:
        lda     #0
        sta     JN
        ldx     #9
BJ1:    cpx     TURN            ; the others: alive, not the shooter
        beq     BJ5
        lda     TX,x
        bpl     BJ5
        jsr     TOPX
        sta     BJT
        ldy     JN              ; insert, sorted by top
BJ3:    dey
        bmi     BJ4
        lda     JS,y
        stx     MTMP2
        tax
        jsr     TOPX
        ldx     MTMP2
        cmp     BJT
        bcc     BJ4
        beq     BJ4
        lda     JS,y
        sta     JS+1,y
        jmp     BJ3
BJ4:    iny
        txa
        sta     JS,y
        inc     JN
BJ5:    dex
        bpl     BJ1
; pass 1: in top order, A if 6 rows below A's last, else B if below B's
        lda     #$F0            ; (far above row 0)
        sta     BJL
        sta     BJL+1
        lda     #0
        sta     BJK             ; A's count
        sta     BJN             ; B's
        ldy     #0
BJ6:    cpy     JN
        bcs     BJ8
        lda     #0
        sta     JL,y
        jsr     TOPY
        sta     BJT
        sec
        sbc     BJL
        cmp     #P1H+SEAMH
        bcc     BJ7             ; (BJL F0: the difference wraps above 6)
        lda     BJK
        cmp     #JLIST-1
        bcs     BJ7
        inc     BJK
        lda     BJT
        sta     BJL
        lda     #1
        sta     JL,y
        bne     BJ7Z
BJ7:    lda     BJT
        sec
        sbc     BJL+1
        cmp     #P1H+SEAMH
        bcc     BJ7Z
        lda     BJN
        cmp     #JLIST-1
        bcs     BJ7Z
        inc     BJN
        lda     BJT
        sta     BJL+1
        lda     #2
        sta     JL,y
BJ7Z:   iny
        bne     BJ6
; pass 2: a tank in one list goes in the other too if it fits there
BJ8:    ldy     #0
BJ9:    cpy     JN
        bcs     BJ11
        lda     JL,y
        beq     BJ10            ; dropped (three share its rows)
        cmp     #3
        beq     BJ10
        eor     #3              ; the other list
        sta     BJT
        jsr     FITS
        bcs     BJ10
        lda     JL,y
        ora     BJT
        sta     JL,y
BJ10:   iny
        bne     BJ9
; the job tables: five, a plane each, 12 bytes (A's six, B's six)
BJ11:   lda     #0
        sta     BJT             ; the table
BJ12:   lda     #PB_STAGE
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        lda     #1
        sta     BJK             ; the list (1 A, 2 B)
BJ13:   lda     #0
        sta     BJN             ; jobs written
        ldy     #0
BJ14:   cpy     JN
        bcs     BJ16
        lda     JL,y
        and     BJK
        beq     BJ15
        lda     BJN
        cmp     #JLIST-1
        bcs     BJ15
        jsr     TVAL            ; table BJT's value for sorted Y, job BJN
        sta     FNRSEL+FH_PATHC
        inc     BJN
BJ15:   iny
        bne     BJ14
BJ16:   lda     BJN             ; the rest: "past the end"
        cmp     #JLIST
        bcs     BJ17
        lda     BJT
        bne     BJ16A
        lda     #FROWS          ; (SROW: the end; the others: 0)
        bne     BJ16B
BJ16A:  lda     #0
BJ16B:  sta     FNRSEL+FH_PATHC
        inc     BJN
        bne     BJ16
BJ17:   lda     BJK
        cmp     #2
        beq     BJ18
        lda     #2
        sta     BJK
        bne     BJ13
BJ18:   ldx     BJT             ; the table's plane, bytes 102-113
        inx
        txa
        lsr     a
        sta     CBD+1
        lda     #0
        ror     a
        ora     #JB
        sta     CBD
        lda     #JLIST*2
        sta     CBC
        lda     #0
        tax
        ldy     #FB_PPOKE
        jsr     FBLIT
        inc     BJT
        lda     BJT
        cmp     #5
        bne     BJ12
; JX0: each list's first job's clock
        lda     #1
        sta     BJK
BJ19:   ldy     #0
BJ20:   cpy     JN
        bcs     BJ21
        lda     JL,y
        and     BJK
        bne     BJ22
        iny
        bne     BJ20
BJ21:   lda     #0
        beq     BJ23
BJ22:   ldx     JS,y
        lda     TX,x
        and     #$7F
        jsr     CLOCK
BJ23:   pha
        lda     BJK
        lsr     a
        clc
        adc     #(1*$80+114)&$FF
        sta     CBD
        lda     #(1*$80+114)>>8
        sta     CBD+1
        pla
        ldx     #0
        ldy     #FB_POKE
        jsr     FBLIT
        lda     BJK
        cmp     #2
        beq     BJ24
        lda     #2
        sta     BJK
        bne     BJ19
; the sprite planes: plane 0 (A) and plane 3 (B), rows 0-79's low nibble:
; the members in top order, each its three rows of shape
BJ24:   lda     #1
        sta     BJK
BJ25:   lda     #PB_STAGE
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        lda     #0
        sta     BJY             ; the row
        sta     BJN             ; the sorted index
BJ26:   ldy     BJN
        cpy     JN
        bcs     BJ29            ; no more: blank to the end
        inc     BJN
        lda     JL,y
        and     BJK
        beq     BJ26
        jsr     TOPY            ; its top, its shape
        sta     BJT
        ldx     JS,y
        lda     TA,x
        ldx     #0
        cmp     #60
        bcc     BJ27
        ldx     #P1H
        cmp     #121
        bcc     BJ27
        ldx     #P1H*2
BJ27:   stx     BJL+1
BJ28:   lda     BJY             ; blank rows to its top
        cmp     BJT
        bcs     BJ28A
        lda     #0
        jsr     NIBOUT
        jmp     BJ28
BJ28A:  ldx     BJL+1           ; its three rows (a top above the row: the
        lda     P1SHP,x         ;   list's tanks are 6 apart, never)
        jsr     NIBOUT
        inc     BJL+1
        ldx     BJL+1
        lda     P1SHP,x
        jsr     NIBOUT
        inc     BJL+1
        ldx     BJL+1
        lda     P1SHP,x
        jsr     NIBOUT
        jmp     BJ26
BJ29:   lda     BJY
        cmp     #FROWS
        bcs     BJ30
        lda     #0
        jsr     NIBOUT
        jmp     BJ29
BJ30:   lda     BJK             ; PATHPOKE: plane 0 or 3, rows 0-79
        cmp     #2
        beq     BJ31
        lda     #0
        ldx     #0
        beq     BJ32
BJ31:   lda     #(3*$80)&$FF
        ldx     #(3*$80)>>8
BJ32:   sta     CBD
        stx     CBD+1
        lda     #FROWS
        sta     CBC
        lda     #0
        tax
        ldy     #FB_PPOKE
        jsr     FBLIT
        lda     BJK
        cmp     #2
        beq     BJ33
        lda     #2
        sta     BJK
        jmp     BJ25
BJ33:   rts
; NIBOUT -- row BJY's byte: its plane's PF0 bits and nibble A (rows past
; the field are dropped); the row moves on
NIBOUT: ldy     BJY
        cpy     #FROWS
        bcs     NO9
        sta     MTMP
        lda     BJK
        cmp     #2
        beq     NO1
        lda     MT0,y
        jmp     NO2
NO1:    lda     MT3,y
NO2:    and     #$F0
        ora     MTMP
        sta     FNRSEL+FH_PATHC
NO9:    inc     BJY
        rts

; TOPX / TOPY -- seat X's (sorted Y's) top row: y - 3, not under 0. X, Y kept.
TOPY:   stx     MTMP
        ldx     JS,y
        jsr     TOPX
        ldx     MTMP
        rts
TOPX:   lda     TY,x
        sec
        sbc     #P1H
        bcs     TP1
        lda     #0
TP1:    rts

; FITS -- carry clear if sorted Y fits list BJT (1 A, 2 B): fewer than
; JLIST-1 members and none within 6 rows. Y kept.
FITS:   jsr     TOPY
        sta     BJY
        sty     BJN
        ldx     #0              ; members counted
        ldy     #0
FT1:    cpy     JN
        bcs     FT3
        cpy     BJN
        beq     FT2
        lda     JL,y
        and     BJT
        beq     FT2
        inx
        jsr     TOPY
        sec
        sbc     BJY
        bcs     FT1A
        eor     #$FF
        adc     #1
FT1A:   cmp     #P1H+SEAMH
        bcc     FT9
FT2:    iny
        bne     FT1
FT3:    ldy     BJN
        cpx     #JLIST-1
        rts                     ; (carry clear: under the cap)
FT9:    ldy     BJN
        sec
        rts

; TVAL -- table BJT's byte for sorted Y as job BJN of its list. Y kept.
TVAL:   ldx     JS,y
        lda     BJT
        bne     TV1
        jsr     TOPY            ; SROW: its seam's row (job 0: its top)
        ldx     BJN
        beq     TV0
        sec
        sbc     #SEAMH
TV0:    rts
TV1:    cmp     #1
        bne     TV2
        lda     SEATCOL,x       ; SCOL
        rts
TV2:    lda     TX,x            ; SHM / SVL / SVH: from its column
        and     #$7F
        tax
        lda     BJT
        cmp     #2
        bne     TV3
        lda     XHM,x
        rts
TV3:    pha
        lda     XVK,x
        tax
        pla
        cmp     #3
        bne     TV4
        lda     VARL,x
        rts
TV4:    lda     VARH,x
        rts

        INCLUDE "blit.inc"
        INCLUDE "posobj.inc"

DSTART:
; column -> plane, mask
COLREG: db      0,0,0,0, 1,1,1,1,1,1,1,1, 2,2,2,2,2,2,2,2
        db      3,3,3,3, 4,4,4,4,4,4,4,4, 5,5,5,5,5,5,5,5
COLMSK: db      $10,$20,$40,$80, $80,$40,$20,$10,$08,$04,$02,$01, $01,$02,$04,$08,$10,$20,$40,$80
        db      $10,$20,$40,$80, $80,$40,$20,$10,$08,$04,$02,$01, $01,$02,$04,$08,$10,$20,$40,$80
; by OFF_SKY: plain, gradient, stars, storm, sunset, cavern, black (M2's;
; Checkpoint 1 settles them)
SKYCOL: db      $86,$84,$00,$06,$36,$02,$00,$86
DIRTCOL: db     $D6,$C6,$C4,$D4,$F4,$F6,$D4,$D6
SEATCOL: db     $1C,$46,$86,$C8,$3A,$0E,$56,$98,$2C,$DA
NPLO:   db      (MT0+1)&$FF,(MT3+1)&$FF
NPHI:   db      (MT0+1)>>8,(MT3+1)>>8
P0SL:   db      P0S0&$FF,P0S1&$FF,P0S2&$FF
P0SHI:  db      P0S0>>8,P0S1>>8,P0S2>>8
; player 1's nibble shapes (4 pixels, drawn double width): right, up, left
P1SHP:  db      %0011,%0110,%1111, %0100,%0110,%1111, %1100,%0110,%1111
        INCLUDE "xtab.inc"
        END
