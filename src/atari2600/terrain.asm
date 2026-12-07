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
TE2:    cmp     #ENUNIT
        bne     TE2A
        jmp     UNHOP
TE2A:   cmp     #ENTALL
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
PASSCOST EQU    56              ; ticks a pass may take (and the trip home)

; VBHOP -- the vblank's hop: the request's columns while the time lasts
; (SPASS: a load's are the blank pictures'), keeping FSETUP's; then the
; objects and the kernel's cells (FSETUP last: its cells are the pool's,
; which SPASS spends), then back.
FSCOST  EQU     21              ; ticks FSETUP and the trip home take
VBHOP:  lda     RFLAGS
        and     #RF_LOAD
        bne     VB9
        lda     TCOL            ; (columns to write: the cart idle first)
        cmp     TEND
        bcs     VB9
        lda     #FSCOST+SPFIX
        jsr     TXWAIT
        bcs     VB9
        lda     #FSCOST
        sta     TRES
VB1:    lda     TCOL
        cmp     TEND
        bcs     VB9
        bit     TIMINT
        bmi     VB9
        jsr     SPASS
        bcc     VB1
VB9:    jsr     FSETUP
        jmp     TBACK

; UNHOP -- the overscan's hop while a shot plays (after the player's): the
; settle's columns while the time lasts, then on to the link. (No JSR depth
; to spare: SPASS -> GETB -> PEEKB -> FBLIT is the stack's 8 bytes.)
UNHOP:  lda     #UNRES          ; (the link, the decoder and the trip home
        sta     TRES            ;   after it: a weapon 21 on flat ground ran
                                ;   the overscan a line long with none)
UN1:    lda     TCOL
        cmp     TEND
        bcs     UN9
        bit     TIMINT
        bmi     UN9
        jsr     SPASS
        bcc     UN1
UN9:    bit     TIMINT          ; the units took the overscan to its end:
        bmi     UNHOME          ;   home now (the link and the decoder
        lda     INTIM           ;   would do nothing, and their hops cost
        cmp     #UNSKIP         ;   two lines: a 263-line frame)
        bcc     UNHOME
        lda     #ENWORK
        sta     MENT
        lda     #BKNET
        jmp     MGOTO
UNHOME: lda     MRET            ; (as the decoder hands back)
        and     #$0F
        sta     MENT
        lda     MRET
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        jmp     MGOTO

; LDHOP -- a blank picture's work, after the jobs bank's (player 1's jobs if
; the tanks changed): the terrain request's passes while the picture lasts;
; the field is in when its version is and no request waits.
LDHOP:  lda     TCOL            ; (a request: the cart idle first)
        cmp     TEND
        bcs     LD1
        lda     #PASSCOST
        jsr     TXWAIT
        bcs     LD9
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
        stx     TPC0
        lda     COLREG,x
        sta     TPL
        lda     #0
        sta     EVN
        sta     TMSK
        sta     SMSK
        sta     YST
        sta     TROW            ; (a column SPASS began: written whole now)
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
        bcs     TRSS
        jsr     ADDEV
TRSS:   lda     SMSK            ; simple (dirt from a row down, or none)
        ora     TM
        sta     SMSK
        jmp     TRN
TRE:    jsr     GETB
        jmp     TRSS
TRP:    jsr     GETB
        and     #$0F
        sta     TPN
        sta     TLAST           ; (one pair to the bottom is simple)
TRP1:   jsr     GETB
        jsr     ADDEV           ; (a top is always < FROWS)
        jsr     GETB
        cmp     #FROWS
        bcs     TRP2
        jsr     ADDEV
        jmp     TRP3
TRP2:   lda     TLAST
        cmp     #1
        bne     TRP3
        lda     SMSK
        ora     TM
        sta     SMSK
TRP3:   dec     TPN
        bne     TRP1
TRN:    lda     TMSK
        ora     TM
        sta     TMSK
        inc     TCOL
        jmp     TR2
TREMIT: lda     TMSK
        eor     #$FF
        sta     KEEP
        jsr     EMIT
        jsr     SIMPUT
; MKFORGET -- the marks in columns TPC0..TCOL-1 are gone (the columns'
; new entries replaced them): forget them, and draw them again
MKFORGET:
        ldx     #9
MF1:    lda     TX,x
        and     #TX_MARK
        beq     MF2
        lda     TX,x
        and     #$3F
        cmp     TPC0
        bcc     MF2
        cmp     TCOL
        bcs     MF2
        lda     TX,x
        and     #(~TX_MARK)&$FF
        jsr     MKTX
        lda     RFLAGS
        ora     #RF_JOBS
        sta     RFLAGS
MF2:    dex
        bpl     MF1
        rts
TPC0    EQU     POOL+30         ; the pass's first column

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
        jsr     EMIT
        lda     #0              ; (not simple)
        sta     SMSK
        jsr     SIMPUT
        jmp     MKFORGET

; ---------------------------------------------------------------- EMIT
; Rows YST..YSTOP-1 of plane TPL: (old & KEEP) | RUN, RUN toggled at each
; event, streamed into PB_STAGE; then one PATHPOKE. X = the event index.
; EMIT starts with RUN 0; EMITR with the RUN the caller set (every event is
; then past YST).
EMIT:   lda     #0              ; (RUN: the pass's columns are air at YST)
        sta     RUN
EMITR:  lda     #PB_STAGE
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
        ldx     #0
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

; ---------------------------------------------------------------- SPASS
; One slice of the request's next column (TCOL < TEND), the column alone: a
; settle's during a shot, or a G frame's on a showing field. Its entry is
; read again for every slice; TCUR moves past it when the column is done.
; A column that is dirt from a row down (or none), written over one that was
; too (SIMPLE), changes only between the two tops: those rows alone are
; written. A slice is as many rows as the time left allows.
; Out: carry set = no time (TROW keeps what is known), clear = progress.
SPFIX   EQU     18              ; ticks the entry, the scan and the rest need
UNRES   EQU     0               ; ticks the overscan's hops after the units keep
UNSKIP  EQU     3               ; ticks under which the link and decoder wait
SPPMAX  EQU     6               ; span pairs a slice may parse in an overscan
                                ;   (~25 ticks at its terrain hop: SPEND, a
                                ;   tick a pair, a row)
SPEND   EQU     17              ; ticks after the scan besides the rows
SCANMAX EQU     40              ; rows a scan for the old top may take (more:
                                ;   every row is written, in slices)
FW      EQU     40              ; the field's columns
SE      EQU     SMSK            ; (the entry's first byte)
ST      EQU     TMSK            ; (its first top, FROWS: none; bit 7: simple)
SCUR0   EQU     TPC             ; (TCUR at the entry)
SPASS:  lda     INTIM
        sec
        sbc     TRES
        bcc     SPNT0
        cmp     #SPFIX
        bcs     SP00
SPNT0:  sec
        sec                     ; no time
        rts
SP00:   lda     TCUR
        sta     SCUR0
        ldx     TCOL
        cpx     #FW
        bcc     SP1
        jsr     ENTSKIP         ; a column past the field: its entry skipped
        inc     TCOL
        clc
        rts
SP1:    lda     COLREG,x
        sta     TPL
        lda     COLMSK,x
        sta     TM
        eor     #$FF
        sta     KEEP
        lda     TPL             ; PP = the plane
        lsr     a
        ora     #FNTEXT>>8
        sta     PP+1
        lda     #0
        ror     a
        sta     PP
; the entry: dirt from a row down, none, or spans (simple: one, to the end)
        jsr     PEEKB
        sta     SE
        cmp     #$F0
        bcc     SP2
        bne     SP3
        lda     #FROWS          ; none
SP2:    cmp     #FROWS
        bcc     SP2A
        lda     #FROWS
SP2A:   ora     #$80
        sta     ST
        bne     SP4
SP3:    inc     TCUR
        jsr     PEEKB           ; the first top
        sta     ST
        lda     SE
        cmp     #$F1
        bne     SP3A
        inc     TCUR
        jsr     PEEKB           ; one pair: to the bottom?
        cmp     #FROWS
        bcc     SP3A
        lda     ST
        ora     #$80
        sta     ST
SP3A:   lda     SCUR0
        sta     TCUR
; the rows it changes: known (a later slice), or found now
SP4:    lda     TROW
        bpl     SP5
        and     #$7F
        sta     YST
        jmp     SP8
SP5:    lda     #0
        sta     YST
        lda     #FROWS
        sta     TBEND
        lda     ST
        bpl     SP8             ; spans: every row
        ldy     #SIMB           ; the old column simple too?
        lda     (PP),y
        and     TM
        beq     SP8
        lda     ST              ; both: the old top, from the new
        and     #$7F
        tay
        ldx     #SCANMAX
        cpy     #FROWS
        beq     SPU
        lda     (PP),y
        and     TM
        bne     SPU
SPD:    iny                     ; air at the new top: the old is lower
        cpy     #FROWS
        beq     SPD1
        dex
        beq     SP8             ; (too far: every row)
        lda     (PP),y
        and     TM
        beq     SPD
SPD1:   sty     TBEND           ; [new, old)
        lda     ST
        and     #$7F
        sta     YST
        jmp     SP6
SPU:    tya                     ; dirt at the new top, or none: the old is
        beq     SPU2            ;   the same or higher
SPU1:   dex
        beq     SP8             ; (too far: every row)
        dey
        lda     (PP),y
        and     TM
        beq     SPU1A
        tya
        bne     SPU1
        beq     SPU2
SPU1A:  iny
SPU2:   sty     YST             ; [old, new)
        lda     ST
        and     #$7F
        sta     TBEND
SP6:    lda     YST
        cmp     TBEND
        bcc     SP8
        jmp     SPDONE          ; nothing changes
; this slice: as many rows as the time allows (2 a tick)
SP8:    lda     SE              ; spans: a tick a pair to parse them
        cmp     #$F1
        lda     #0
        bcc     SP8P
        lda     SE
        and     #$0F
SP8P:   clc
        adc     TRES
        sta     NEXTR           ; (scratch: the ticks kept)
        lda     INTIM
        sec
        sbc     NEXTR
        bcc     SP8N
        sbc     #SPEND
        bcc     SP8N
        bne     SP8A
SP8N:   jmp     SPNO
SP8A:   cmp     #FROWS/2
        bcc     SP8C
        lda     #FROWS/2
SP8C:   asl     a
        clc
        adc     YST
        cmp     TBEND
        bcc     SP8B
        lda     TBEND
SP8B:   sta     YSTOP
; RUN at YST, and the events in (YST, YSTOP)
        lda     #0
        sta     RUN
        sta     EVN
        lda     SE
        cmp     #$F1
        bcs     SPE2
        lda     ST              ; one top (FROWS: none)
        and     #$7F
        cmp     YST
        beq     SPE1
        bcs     SPE1A
SPE1:   lda     TM              ; dirt at YST
        sta     RUN
        bne     SPEM
SPE1A:  cmp     YSTOP
        bcs     SPEM
        jsr     SPEV
        jmp     SPEM
SPE2:   inc     TCUR            ; spans: the pairs in order
        and     #$0F
        sta     TPN
SPE3:   lda     TPN
        beq     SPEM
        dec     TPN
        jsr     GETB
        sta     NEXTR           ; its top
        jsr     GETB
        sta     TLAST           ; its end
        cmp     YST
        bcc     SPE3            ; above the slice
        beq     SPE3
        lda     NEXTR
        cmp     YST
        beq     SPE4
        bcs     SPE5
SPE4:   lda     TM              ; YST is inside it
        sta     RUN
        bne     SPE6
SPE5:   cmp     YSTOP
        bcs     SPEM            ; below the slice: so are the rest
        jsr     SPEV
        bcs     SPEM
SPE6:   lda     TLAST
        cmp     YSTOP
        bcs     SPEM
        jsr     SPEV
        bcc     SPE3
SPEM:   lda     SCUR0
        sta     TCUR
        jsr     EMITR
        lda     YSTOP
        cmp     TBEND
        bcs     SPDONE
        ora     #$80            ; more of it next time
        sta     TROW
        clc
        rts
SPNO:   lda     SE              ; no time for a row. A column of more pairs
        cmp     #$F1            ;   than an overscan can parse with a row
        bcc     SPNO1           ;   (SPPMAX): a blank picture writes it
        and     #$0F            ;   whole (LDHOP's TPASS), or the settle
        cmp     #SPPMAX+1       ;   would wait for ever
        bcc     SPNO1
        lda     RFLAGS
        ora     #RF_LOAD
        sta     RFLAGS
SPNO1:  lda     YST             ; what is known stays
        ora     #$80
        sta     TROW
SPNT:   sec
        rts
; the column is written: its entry passed, SIMPLE kept, its marks forgotten
SPDONE: lda     #0
        sta     TROW
        lda     SCUR0
        sta     TCUR
        jsr     ENTSKIP
        lda     #0
        sta     SMSK
        lda     ST
        bpl     SPD2
        lda     TM
        sta     SMSK
SPD2:   jsr     SIMPUT
        ldx     TCOL
        stx     TPC0
        inc     TCOL
        jsr     MKFORGET
        clc
        rts
; SPEV -- an event at row A (in order), if there is room; if not, the slice
; ends there (YSTOP = A) and carry is set.
SPEV:   ldx     EVN
        cpx     #NEV
        bcc     SPV1
        sta     YSTOP
        rts
SPV1:   sta     EVR,x
        lda     TM
        sta     EVM,x
        inc     EVN
        clc
        rts
; ENTSKIP -- TCUR past the entry there
ENTSKIP: jsr    PEEKB
        inc     TCUR
        cmp     #$F1
        bcc     ES9
        and     #$0F
        asl     a
        clc
        adc     TCUR
        sta     TCUR
ES9:    rts
; SIMPUT -- plane TPL's SIMPLE byte: the pass's columns (KEEP clear) = SMSK.
SIMPUT: ldy     #SIMB
        lda     (PP),y
        and     KEEP
        ora     SMSK
        cmp     (PP),y
        beq     SI9
        pha
        lda     PP              ; the plane's offset: (TPL & 1) << 7, TPL >> 1
        ora     #SIMB
        sta     CBD
        lda     TPL
        lsr     a
        sta     CBD+1
        pla
        ldx     #0
        ldy     #FB_POKE
        jmp     FBLIT
SI9:    rts

; ---------------------------------------------------------------- bytes
; GETB / PEEKB -- the entry byte at TCUR (and GETB moves on). X and Y are
; not kept: no caller needs them (and the stack has no room to save them).
GETB:   jsr     PEEKB
        inc     TCUR
        rts
PEEKB:  lda     TWIN
        cmp     #WINMAX+1
        bcs     PK2             ; none
        lda     TCUR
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
        cmp     #WINMAX+1
        bcc     PK3
        lda     #WINMAX
PK3:    sta     TWIN
        ldx     #0
        ldy     #FB_PPOKE
        jsr     FBLIT
        lda     TCUR
        sec
        sbc     TWIN
        jmp     PK1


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
        lda     #$FF            ; the shells: none, unless a segment plays
        sta     S0Y
        sta     S1Y
        lda     #0
        sta     M0X
        sta     M1X
        jsr     P0CELLS
        lda     LF2
        and     #LF_PLAY
        beq     FS0
        jsr     SHOTS
FS0:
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
        lda     TY,x            ; (under the field: not shown)
        cmp     #FROWS+1
        bcs     P0OFF
        lda     TX,x
        and     #$3F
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

; SHOTS -- what a playing segment shows (its cells: bdefs.inc): the two
; tracks' heads as the missiles, the fireball as player 0 (over the
; shooter), a flash as the sky.
SHOTS:  ldx     #0
        jsr     HEAD
        sta     S0Y
        sty     M0X
        ldx     #TRKSZ
        jsr     HEAD
        sta     S1Y
        sty     M1X
        lda     FBN
        beq     SH2
        lda     FBX
        sta     P0X
        lda     FBY
        sta     P0TOP
        lda     #3              ; (P0S3: the blob)
        sta     P0SH
        lda     #0
        sta     REFP0
        lda     FBS
        sta     NUSIZ0
        lda     MFRAME
        and     #3
        tax
        lda     FIRECOL,x
        sta     COLUP0
SH2:    lda     FLN
        beq     SH3
        lda     FLC
        sta     COLUBK
SH3:    rts
; HEAD -- the track at X's head: A = its row, Y = its missile's colour clock
; (the pixel's middle two); A = $FF when it is off or off the field.
HEAD:   lda     T0N,x
        beq     HDOFF
        lda     T0X+1,x         ; x = X >> 12: 0-39
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     MTMP
        lda     T0X+2,x
        cmp     #3
        bcs     HDOFF
        asl     a
        asl     a
        asl     a
        asl     a
        ora     MTMP
        cmp     #FW
        bcs     HDOFF
        asl     a
        asl     a
        ora     #1
        tay
        lda     T0Y+1,x         ; y = Y >> 12: 0-79
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     MTMP
        lda     T0Y+2,x
        cmp     #5
        bcs     HDOFF
        asl     a
        asl     a
        asl     a
        asl     a
        ora     MTMP
        cmp     #FROWS
        bcs     HDOFF
        rts
HDOFF:  lda     #$FF
        ldy     #0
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

        INCLUDE "blit.inc"
        IF      ((*+3)&$FF) > $FC       ; (POSOBJ's loop on one page: its
        ORG     (*+$100)&$FF00          ;   cycles are counted)
        ENDIF
        INCLUDE "posobj.inc"
; MKTX -- TX for seat X = A (a POKE); X kept (mark.inc's, for MKFORGET)
MKTX:   pha
        txa
        clc
        adc     #TXB&$FF
        sta     CBD
        lda     #TXB>>8
        sta     CBD+1
        pla
        stx     MTMP2
        ldx     #0
        ldy     #FB_POKE
        jsr     FBLIT
        ldx     MTMP2
        rts
TX_MARK EQU     $40

DSTART:
; column -> plane, mask
COLREG: db      0,0,0,0, 1,1,1,1,1,1,1,1, 2,2,2,2,2,2,2,2
        db      3,3,3,3, 4,4,4,4,4,4,4,4, 5,5,5,5,5,5,5,5
COLMSK: db      $10,$20,$40,$80, $80,$40,$20,$10,$08,$04,$02,$01, $01,$02,$04,$08,$10,$20,$40,$80
        db      $10,$20,$40,$80, $80,$40,$20,$10,$08,$04,$02,$01, $01,$02,$04,$08,$10,$20,$40,$80
; by OFF_SKY: plain, gradient, stars, storm, sunset, cavern, black: dark skies,
; mid dirt, bright tanks (Checkpoint 1)
        INCLUDE "colors.inc"    ; (SKYCOL, DIRTCOL, SEATCOL, FIRECOL)
NPLO:   db      (MT0+1)&$FF,(MT3+1)&$FF
NPHI:   db      (MT0+1)>>8,(MT3+1)>>8
P0SL:   db      P0S0&$FF,P0S1&$FF,P0S2&$FF,P0S3&$FF
P0SHI:  db      P0S0>>8,P0S1>>8,P0S2>>8,P0S3>>8
        END
