; jobs.asm -- bank 7: player 1's jobs (BUILDJOBS) and the tanks' marks, a
; blank picture's work when the tanks changed (RF_JOBS). The field's blank
; picture comes here first (ENLOAD), then goes on to the terrain bank's
; passes (which hand back to the field).
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "fieldsyms.inc"
        INCLUDE "proto.inc"

P1H     EQU     3               ; a tank's rows
JOBST   EQU     190             ; ticks a half of the jobs may take

        ORG     $1000
JENTRY: lda     #JOBST          ; the cart idle first (or not this picture)
        jsr     TXWAIT
        bcs     JE1
        lda     LF2             ; the jobs' second half (the tables)?
        and     #LF_JOBS2
        beq     JE0
        jsr     BJSORT
        jsr     BJTABS
        lda     LF2
        and     #(~LF_JOBS2)&$FF
        sta     LF2
        jmp     JE1
JE0:    lda     RFLAGS          ; the first (the marks, the sprite planes)
        and     #RF_JOBS
        beq     JE1
        jsr     BJSORT
        jsr     BJMARKS
        jsr     BJSPR
        lda     RFLAGS
        and     #(~RF_JOBS)&$FF
        sta     RFLAGS
        lda     LF2
        ora     #LF_JOBS2
        sta     LF2
JE1:    lda     #ENLOAD         ; on to the terrain bank's passes
        sta     MENT
        lda     #BKTERR
        jmp     MGOTO

; ---------------------------------------------------------------- BUILDJOBS
; Player 1's jobs from the seat tables: the others (alive, not the shooter)
; by their top row; each into list A (even frames) if no tank of A is within
; 6 rows (3 of tank, 3 of seam), else B; then into the other list too where
; it fits (so only tanks that share rows take turns). Then each list's job
; tables and its sprite plane. Blank pictures' work: too much for one
; (~14K cycles), so two in a row (no kernel between them reads half of it):
; RF_JOBS sorts, marks and writes the sprite planes, then LF_JOBS2 sorts
; again and writes the job tables.
JN      EQU     POOL+0
JS      EQU     POOL+1          ; 10: the seats, by top: seat | lists << 4
JT      EQU     POOL+11         ; 10: their tops (ten with no shooter: the
JLA     EQU     $10             ;   defence window; nine overran into JT)
BJT     EQU     POOL+21         ; scratch
BJK     EQU     POOL+22
BJN     EQU     POOL+23
BJY     EQU     POOL+24
BJL     EQU     POOL+27         ; 2: the last top in A, in B (pass 1)
BJP     EQU     MKP             ; (the sprite plane's rows: after the marks)
BJSORT: lda     #0
        sta     JN
        ldx     #9
BJ1:    cpx     TURN            ; the others: alive, not the shooter, on the
        beq     BJ5             ;   field (a tank can be under it: a seam
        lda     TX,x            ;   past row 79 would run the kernel on)
        bpl     BJ5
        lda     TY,x
        cmp     #FROWS+1
        bcs     BJ5
        lda     TY,x            ; its top: y - 3, not under 0
        sec
        sbc     #P1H
        bcs     BJ2
        lda     #0
BJ2:    sta     BJT
        ldy     JN              ; insert, sorted by top (after equal ones)
BJ3:    dey
        bmi     BJ4
        lda     JT,y
        cmp     BJT
        bcc     BJ4
        beq     BJ4
        sta     JT+1,y
        lda     JS,y
        sta     JS+1,y
        jmp     BJ3
BJ4:    iny
        lda     BJT
        sta     JT,y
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
        lda     JT,y
        sec
        sbc     BJL
        cmp     #P1H+SEAMH
        bcc     BJ7             ; (BJL F0: the difference wraps above 6)
        lda     BJK
        cmp     #JLIST-1
        bcs     BJ7
        inc     BJK
        lda     JT,y
        sta     BJL
        lda     JS,y
        ora     #JLA
        sta     JS,y
        bne     BJ7Z
BJ7:    lda     JT,y
        sec
        sbc     BJL+1
        cmp     #P1H+SEAMH
        bcc     BJ7Z
        lda     BJN
        cmp     #JLIST-1
        bcs     BJ7Z
        inc     BJN
        lda     JT,y
        sta     BJL+1
        lda     JS,y
        ora     #JLA*2
        sta     JS,y
BJ7Z:   iny
        bne     BJ6
; pass 2: a tank in one list goes in the other too if it fits there
BJ8:    ldy     #0
BJ9:    cpy     JN
        bcs     BJ11
        lda     JS,y
        and     #JLA*3
        beq     BJ10            ; dropped (three share its rows)
        cmp     #JLA*3
        beq     BJ10
        eor     #JLA*3          ; the other list
        sta     BJT
        jsr     FITS
        bcs     BJ10
        lda     JS,y
        ora     BJT
        sta     JS,y
BJ10:   iny
        bne     BJ9
BJ11:   rts
; the marks: off for the dead and the shooter, on for a tank in no list,
; off for the others
BJMARKS: ldx    #9
BJ11Q:  lda     TX,x
        bmi     BJ11R
        jsr     MKOFF
BJ11R:  dex
        bpl     BJ11Q
        ldx     TURN
        cpx     #10
        bcs     BJ11A
        jsr     MKOFF
BJ11A:  ldy     #0
BJ11B:  cpy     JN
        bcs     BJ11E
        sty     BJN
        lda     JS,y
        and     #$0F
        tax
        lda     JS,y
        and     #JLA*3
        bne     BJ11C
        jsr     MKON
        jmp     BJ11D
BJ11C:  jsr     MKOFF
BJ11D:  ldy     BJN
        iny
        bne     BJ11B
BJ11E:  rts
; the job tables: five, a plane each, 12 bytes (A's six, B's six)
BJTABS: lda     #0
        sta     BJT             ; the table
BJ12:   lda     #PB_STAGE
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        lda     #JLA
        sta     BJK             ; the list
BJ13:   lda     #0
        sta     BJN             ; jobs written
        ldy     #0
BJ14:   cpy     JN
        bcs     BJ16
        lda     JS,y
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
        cmp     #JLA*2
        beq     BJ18
        lda     #JLA*2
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
        lda     #JLA
        sta     BJK
BJ19:   ldy     #0
BJ20:   cpy     JN
        bcs     BJ21
        lda     JS,y
        and     BJK
        bne     BJ22
        iny
        bne     BJ20
BJ21:   lda     #0
        beq     BJ23
BJ22:   lda     JS,y
        and     #$0F
        tax
        lda     TX,x
        and     #$3F
        jsr     CLOCK
BJ23:   pha
        lda     BJK             ; (A $10 -> 0, B $20 -> 1)
        lsr     a
        lsr     a
        lsr     a
        lsr     a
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
        cmp     #JLA*2
        beq     BJ33
        lda     #JLA*2
        sta     BJK
        bne     BJ19
BJ33:   rts

; BJSPR -- the sprite planes: plane 0 (A) and plane 3 (B), rows 0-79's low
; nibble (the high is PF0's, kept): the members in top order, each its three
; rows of shape
BJSPR:  lda     #JLA
        sta     BJK
BJ25:   lda     #PB_STAGE
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        lda     #MT0&$FF
        ldx     #MT0>>8
        ldy     BJK
        cpy     #JLA
        beq     BJ25A
        lda     #MT3&$FF
        ldx     #MT3>>8
BJ25A:  sta     BJP
        stx     BJP+1
        lda     #0
        sta     BJY             ; the row
        sta     BJN             ; the sorted index
BJ26:   ldx     BJN
        cpx     JN
        bcs     BJ29            ; no more: blank to the end
        inc     BJN
        lda     JS,x
        and     BJK
        beq     BJ26
        lda     JT,x            ; its top
        sta     BJT
        lda     JS,x            ; its shape, by angle
        and     #$0F
        tay
        lda     TA,y
        ldy     #0
        cmp     #60
        bcc     BJ27
        ldy     #P1H
        cmp     #121
        bcc     BJ27
        ldy     #P1H*2
BJ27:   sty     BJL+1
        ldy     BJY
BJ28:   cpy     BJT             ; blank rows to its top (the list's tanks
        bcs     BJ28A           ;   are 6 apart: never past it)
        lda     (BJP),y
        and     #$F0
        sta     FNRSEL+FH_PATHC
        iny
        bne     BJ28
BJ28A:  lda     #P1H            ; its three rows (none past the field)
        sta     BJL
BJ28B:  cpy     #FROWS
        bcs     BJ28C
        lda     (BJP),y
        and     #$F0
        ldx     BJL+1
        ora     P1SHP,x
        sta     FNRSEL+FH_PATHC
        iny
        inc     BJL+1
        dec     BJL
        bne     BJ28B
BJ28C:  sty     BJY
        jmp     BJ26
BJ29:   ldy     BJY
BJ29A:  cpy     #FROWS
        bcs     BJ30
        lda     (BJP),y
        and     #$F0
        sta     FNRSEL+FH_PATHC
        iny
        bne     BJ29A
BJ30:   lda     BJP             ; PATHPOKE: plane 0 or 3, rows 0-79
        sec
        sbc     #FNTEXT&$FF
        sta     CBD
        lda     BJP+1
        sbc     #FNTEXT>>8
        sta     CBD+1
        lda     #FROWS
        sta     CBC
        lda     #0
        tax
        ldy     #FB_PPOKE
        jsr     FBLIT
        lda     BJK
        cmp     #JLA*2
        beq     BJ33A
        lda     #JLA*2
        sta     BJK
        jmp     BJ25
BJ33A:  rts

; FITS -- carry clear if sorted Y fits list BJT (its JS bit): fewer than
; JLIST-1 members and none within 6 rows. Y kept.
FITS:   sty     BJN
        lda     JT,y
        sta     BJY
        ldx     #0              ; members counted
        ldy     #0
FT1:    cpy     JN
        bcs     FT3
        cpy     BJN
        beq     FT2
        lda     JS,y
        and     BJT
        beq     FT2
        inx
        lda     JT,y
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
TVAL:   lda     JS,y
        and     #$0F
        tax
        lda     BJT
        bne     TV1
        lda     JT,y            ; SROW: its seam's row (job 0: its top)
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
        and     #$3F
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
        INCLUDE "mark.inc"

DSTART:
        INCLUDE "colors.inc"
; player 1's nibble shapes (4 pixels, drawn double width): right, up, left
P1SHP:  db      %0011,%0110,%1111, %0100,%0110,%1111, %1100,%0110,%1111
MKREG:  db      0,0,0,0, 1,1,1,1,1,1,1,1, 2,2,2,2,2,2,2,2
        db      3,3,3,3, 4,4,4,4,4,4,4,4, 5,5,5,5,5,5,5,5
MKMSK:  db      $10,$20,$40,$80, $80,$40,$20,$10,$08,$04,$02,$01, $01,$02,$04,$08,$10,$20,$40,$80
        db      $10,$20,$40,$80, $80,$40,$20,$10,$08,$04,$02,$01, $01,$02,$04,$08,$10,$20,$40,$80
        INCLUDE "xtab.inc"
        END
