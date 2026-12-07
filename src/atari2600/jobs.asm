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

        ORG     $1000
JENTRY: lda     RFLAGS
        and     #RF_JOBS
        beq     JE1
        jsr     BUILDJOBS
        lda     RFLAGS
        and     #(~RF_JOBS)&$FF
        sta     RFLAGS
JE1:    lda     #ENLOAD         ; on to the terrain bank's passes
        sta     MENT
        lda     #BKTERR
        jmp     MGOTO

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
; the marks: on for a tank in no list, off for the others and the shooter
BJ11:   ldx     TURN
        cpx     #10
        bcs     BJ11A
        jsr     MKOFF
BJ11A:  ldy     #0
BJ11B:  cpy     JN
        bcs     BJ11E
        sty     BJN
        ldx     JS,y
        lda     JL,y
        bne     BJ11C
        jsr     MKON
        jmp     BJ11D
BJ11C:  jsr     MKOFF
BJ11D:  ldy     BJN
        iny
        bne     BJ11B
; the job tables: five, a plane each, 12 bytes (A's six, B's six)
BJ11E:  lda     #0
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
        and     #$3F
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
SEATCOL: db     $1E,$4C,$9C,$CC,$2C,$0E,$5C,$AC,$3C,$DC
; player 1's nibble shapes (4 pixels, drawn double width): right, up, left
P1SHP:  db      %0011,%0110,%1111, %0100,%0110,%1111, %1100,%0110,%1111
MKREG:  db      0,0,0,0, 1,1,1,1,1,1,1,1, 2,2,2,2,2,2,2,2
        db      3,3,3,3, 4,4,4,4,4,4,4,4, 5,5,5,5,5,5,5,5
MKMSK:  db      $10,$20,$40,$80, $80,$40,$20,$10,$08,$04,$02,$01, $01,$02,$04,$08,$10,$20,$40,$80
        db      $10,$20,$40,$80, $80,$40,$20,$10,$08,$04,$02,$01, $01,$02,$04,$08,$10,$20,$40,$80
        INCLUDE "xtab.inc"
        END
