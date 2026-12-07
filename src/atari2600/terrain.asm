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
        INCLUDE "../../build/a26/tail.inc"

        ORG     $1000
TENTRY: lda     MENT
        cmp     #ENTALL
        bne     TBACK
        sta     MARKT           ; (the harness's start mark)
        jmp     TREQ            ; (no JSR: the stack is 8 bytes)
TDONE:  sta     MARKT+1         ; (and its end mark)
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

; ---------------------------------------------------------------- TREQ
; Every pass of the request, now. Ends at TDONE.
TREQ:   lda     #$FF
        sta     TWIN
TR1:    lda     TCOL
        cmp     TEND
        bcc     TR1A
        jmp     TDONE
TR1A:   tax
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
        jsr     EMIT
        jmp     TR1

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
        jsr     EMIT
        inc     TCOL
        jmp     TR1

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

        INCLUDE "blit.inc"

DSTART:
; column -> plane, mask
COLREG: db      0,0,0,0, 1,1,1,1,1,1,1,1, 2,2,2,2,2,2,2,2
        db      3,3,3,3, 4,4,4,4,4,4,4,4, 5,5,5,5,5,5,5,5
COLMSK: db      $10,$20,$40,$80, $80,$40,$20,$10,$08,$04,$02,$01, $01,$02,$04,$08,$10,$20,$40,$80
        db      $10,$20,$40,$80, $80,$40,$20,$10,$08,$04,$02,$01, $01,$02,$04,$08,$10,$20,$40,$80
        END
