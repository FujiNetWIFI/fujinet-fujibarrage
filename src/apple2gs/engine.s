;
; engine.s -- the IIgs's picture: the 65816 in its native mode, in bank 1
; beside the screen it draws. (The C is in bank 0, in emulation mode; it
; calls with gs_call, gslow.s, and hands over in page 0: gs.inc.)
;
; The screen is bank 1's $2000-$9FFF; the hardware copies every write to
; bank $E1, which is what shows, unless the shadow is off. A whole new
; screen is made with it off, out of sight, and then shown at once (show).
;
; Text is cells: `want` says what each of the 25 x 40 should be, `shown`
; what it is, and flush draws those that differ. A cell is a word: the
; character, then its ground's and its ink's colour numbers. A row's look
; is its lines' palettes, so a cursor moves by sixteen bytes.
;
; The field is the screen itself. A pixel's colour number says what it is:
; 0-10 a tank, 11-12 sky, 13-14 dirt, 15 fire (tools/apple2gs/art.py). Sky
; and dirt are patterns: a line's are the same 256 bytes from its own start
; (a_hob), so a byte of the screen is always the same byte of the pattern.
;
        .setcpu "65816"
        .include "gs.inc"
        .import a_font, a_textp
        .import vbls
.ifndef MENU
        .import a_sky, a_dirt, a_zero, a_ones, a_hob, a_fline
        .import a_skyp, a_dirtp, a_fires, a_seats, a_hud, a_q32
        .importzp _fx, _fy, _fx1, _fv, _fold, _fent, _ex, _ey, _erx, _ery, _emode, _fld_n
        .export m_sky, m_fx
.else
        .import title_zx0
.endif

ROWS    = 25
COLS    = 40
BLANK   = $EB20                 ; a space: ground 14, ink 11
BLANKH  = $B120                 ; the HUD's: ground 11, ink 1
HUD_ROW = 22
DST     = MK                    ; a cell's place on the screen, its letter
GL      = MT
LK_HUD  = 15

        .segment "B1CODE"
        .a16
        .i16

; native mode, 16-bit registers; the direct page 0, the data bank 1; X the
; call. It must be the segment's first.
entry:  jsr     (calls,x)
        rtl
calls:  .addr   init, show, tfull, flush, tblank, tput, tattr, tinv, tlook, tscroll, tink
.ifdef MENU
        .addr   title
.else
        .addr   fclear, fhud, fpal, fire, hspan, ellipse, cols, dots, keep, bline
.endif

.macro  A8
        sep     #$20
        .a8
.endmacro
.macro  A16
        rep     #$20
        .a16
.endmacro

; a blank that began meanwhile is counted (keeps X, Y)
vpoll:  A8
        lda     f:$00C046
        and     #$08
        beq     :+
        sta     f:$00C047
        lda     f:vbls
        inc
        sta     f:vbls
:       A16
        rts

; ---- start-up ----------------------------------------------------------------
init:   lda     #$FFFF
        sta     cattr
        ldx     #ROWS*2-2
:       lda     #$FFFF
        sta     slook,x
        stz     look,x
        stz     dirty,x
        dex
        dex
        bpl     :-
        lda     #0
        tax
:       sta     f:$E19E00,x     ; (nothing to see yet)
        inx
        inx
        cpx     #$200
        bne     :-
        lda     #SCREEN         ; the lines' addresses
        ldx     #0
:       sta     rowad,x
        clc
        adc     #LINE_B
        inx
        inx
        cpx     #400
        bne     :-
.ifndef MENU
        ldx     #255            ; a byte's nibbles that are sky, that are fire
@byte:  stz     T0
        txa
        and     #$F0
        cmp     #$F0
        beq     @hf
        cmp     #$B0
        beq     @hs
        cmp     #$C0
        bne     @low
@hs:    lda     #$F0
        sta     T0
        bra     @low
@hf:    lda     #$F000
        sta     T0
@low:   txa
        and     #$0F
        cmp     #$0F
        beq     @lf
        cmp     #$0B
        beq     @ls
        cmp     #$0C
        bne     @put
@ls:    lda     #$0F
        bra     @or
@lf:    lda     #$0F00
@or:    ora     T0
        sta     T0
@put:   A8
        lda     T0
        sta     m_sky,x
        lda     T0+1
        sta     m_fx,x
        A16
        dex
        bpl     @byte
.endif
        rts

; ---- a new screen into sight ---------------------------------------------------
; What shows goes black, then the picture out of bank 1, the lines' palettes
; and the colours. (The shadow is on after.)
show:   lda     #0
        ldx     #$1FE
:       sta     f:$E19E00,x
        dex
        dex
        bpl     :-
        A8
        lda     f:$00C035
        and     #$F7
        sta     f:$00C035
        A16
        ldx     #SCREEN
@line:  jsr     vpoll
        ldy     #8
@run:
        .repeat 10, I
        lda     a:I*2,x
        sta     a:I*2,x
        .endrepeat
        txa
        clc
        adc     #20
        tax
        dey
        bne     @run
        cpx     #SCREEN+200*LINE_B
        bcc     @line
        ldx     #0
:       lda     SCB,x           ; the lines' palettes, then the colours
        sta     SCB,x
        inx
        inx
        cpx     #$300
        bne     :-
        rts

; ---- text ------------------------------------------------------------------------

; all of the screen its ground, no cell drawn, the text's palettes (the
; shadow is off: show follows)
tfull:  lda     #$EEEE
        ldx     #200*LINE_B-20
@run:
        .repeat 10, I
        sta     a:SCREEN+I*2,x
        .endrepeat
        txa
        sec
        sbc     #20
        tax
        lda     #$EEEE          ; (keeps the carry)
        bcs     @run
        jsr     vpoll
        ldx     #ROWS*COLS*2-2
        lda     #BLANK
:       sta     shown,x
        dex
        dex
        bpl     :-
        ldx     #ROWS*2-2
:       lda     #$FFFF
        sta     slook,x
        sta     dirty,x
        dex
        dex
        bpl     :-
        ldx     #$1FE
:       lda     a_textp,x
        sta     PALS,x
        dex
        dex
        bpl     :-
        rts

; A = row G0's first cell (x 80), G0 kept
rowat:  lda     G0
        asl
        asl
        adc     G0              ; 5
        asl
        asl
        asl
        asl                     ; 80
        rts

; row G0 is to be drawn
soil:   lda     G0
        asl
        tay
        lda     #1
        sta     dirty,y
        rts

; row G0 all the cell G2
tblank: jsr     soil
        jsr     rowat
        tax
        ldy     #COLS
        lda     G2
:       sta     want,x
        inx
        inx
        dey
        bne     :-
        rts

; the string at G1 (bank 0) into row G0 from column G4, G3 cells at most;
; G2: a character's attribute, and (the high byte) one's with bit 7 set, a
; label's
tput:   jsr     soil
        jsr     rowat
        clc
        adc     G4
        adc     G4
        tay
        jsr     attrs
        ldx     G1
@char:  lda     G3
        beq     @out
        dec     G3
        lda     f:$000000,x
        and     #$FF
        beq     @out
        bit     #$80
        bne     @lab
        ora     T0
        bra     @put
@lab:   and     #$7F
        ora     T1
@put:   sta     want,y
        iny
        iny
        inx
        bra     @char
@out:   rts

; G2's two attributes, each a cell's high byte
attrs:  lda     G2
        and     #$FF00
        sta     T1
        lda     G2
        xba
        and     #$FF00
        sta     T0
        rts

; row G0's cells in other colours (G2, as tput's), its characters kept
tattr:  jsr     soil
        jsr     rowat
        tay
        jsr     attrs
        ldx     #COLS
@cell:  lda     want,y
        and     #$0F00
        cmp     #$0C00          ; (a label's ink)
        beq     @lab
        lda     want,y
        and     #$FF
        ora     T0
        bra     @put
@lab:   lda     want,y
        and     #$FF
        ora     T1
@put:   sta     want,y
        iny
        iny
        dex
        bne     @cell
        rts

; row G0, G3 cells from column G4: ink for ground
tinv:   jsr     soil
        jsr     rowat
        clc
        adc     G4
        adc     G4
        tax
@cell:  lda     want,x
        and     #$0F00
        asl
        asl
        asl
        asl
        sta     T0
        lda     want,x
        and     #$F000
        lsr
        lsr
        lsr
        lsr
        ora     T0
        sta     T0
        lda     want,x
        and     #$FF
        ora     T0
        sta     want,x
        inx
        inx
        dec     G3
        bne     @cell
        rts

; row G0, G3 cells from column G4: the ink G2
tink:   jsr     soil
        jsr     rowat
        clc
        adc     G4
        adc     G4
        tax
        lda     G2
        xba
        sta     T0
@cell:  lda     want,x
        and     #$F0FF
        ora     T0
        sta     want,x
        inx
        inx
        dec     G3
        bne     @cell
        rts

; row G0's look G2
tlook:  jsr     soil            ; (Y: the row's word)
        lda     G2
        sta     look,y
        rts

; rows G0.. (G3 of them) move a row: up (G4) or down
tscroll:
        lda     G0
        asl
        tay
        ldx     G3
        lda     #1
:       sta     dirty,y
        iny
        iny
        dex
        bne     :-
        dec     G3              ; the rows that move
        lda     G3
        asl
        asl
        adc     G3
        asl
        asl
        asl
        asl
        dec
        sta     T0              ; their bytes, less 1
        jsr     rowat
        clc
        adc     #want
        ldx     G4
        beq     @down
        tay                     ; up: from the row after
        adc     #COLS*2
        tax
        lda     T0
        .byte   $54, 1, 1       ; mvn
        lda     G0
        asl
        tax
:       lda     look+2,x
        sta     look,x
        inx
        inx
        dec     G3
        bne     :-
        rts
@down:  adc     T0              ; down: from their end
        tax
        clc
        adc     #COLS*2
        tay
        lda     T0
        .byte   $44, 1, 1       ; mvp
        lda     G0
        clc
        adc     G3
        asl
        tax
:       lda     look-2,x
        sta     look,x
        dex
        dex
        dec     G3
        bne     :-
        rts

; rows G0 to G1 - 1: what differs from what is wanted drawn
flush:  asl     G0
        asl     G1
@row:   ldx     G0
        lda     dirty,x
        beq     @next
        stz     dirty,x
        jsr     frow
        jsr     vpoll
@next:  inc     G0
        inc     G0
        lda     G0
        cmp     G1
        bcc     @row
        rts

frow:   stz     hudf
        lda     look,x
        cmp     #LK_HUD
        bne     :+
        ldy     #$0100
        sty     hudf
:       cmp     slook,x
        beq     @cells
        sta     slook,x
        pha
        txa                     ; its lines' palettes
        asl
        asl
        tay
        pla
        cmp     #LK_HUD
        bne     @four
        lda     #$0F0F
        sta     SCB,y
        sta     SCB+2,y
        sta     SCB+4,y
        sta     SCB+6,y
        bra     @cells
@four:  asl
        asl
        sta     T0
        xba
        ora     T0
        sta     SCB,y
        clc
        adc     #$0101
        sta     SCB+2,y
        adc     #$0101
        sta     SCB+4,y
        adc     #$0101
        sta     SCB+6,y
@cells: lda     G0              ; its first cell: the row x 80
        asl
        asl
        adc     G0
        asl
        asl
        asl
        sta     E0
        tax
        clc
        adc     #COLS*2
        sta     E1
@cell:  lda     want,x
        cmp     shown,x
        beq     @same
        sta     shown,x
        sta     T0
        stx     E2
        lda     E0              ; the row's lines are 16 times its cells' bytes on,
        asl                     ; a cell four bytes
        asl
        asl
        asl
        adc     #SCREEN
        sta     DST
        txa
        sec
        sbc     E0
        asl
        adc     DST
        sta     DST
        jsr     cell
        ldx     E2
@same:  inx
        inx
        cpx     E1
        bcc     @cell
        rts


; cell T0 drawn at DST (hudf: with the HUD's foot)
cell:   lda     T0
        xba
        and     #$FF
        ora     hudf
        cmp     cattr
        beq     :+
        jsr     tabs
:       ldx     DST
        lda     T0
        and     #$FF
        sec
        sbc     #' '
        beq     @space
        bcs     @glyph
@space: jmp     @blank
@glyph:
        asl
        asl
        asl
        adc     #a_font
        sta     GL
        .repeat 8, L
        lda     (GL)            ; a line's pixels, the left four
        and     #$F0
        lsr
        lsr
        lsr
        tay
        .if     L < 4
        lda     tabh,y
        .else
        lda     tabl,y
        .endif
        sta     a:L*LINE_B,x
        lda     (GL)            ; and the right
        and     #$0F
        asl
        tay
        .if     L < 4
        lda     tabh,y
        .else
        lda     tabl,y
        .endif
        sta     a:L*LINE_B+2,x
        .if     L < 7
        inc     GL
        .endif
        .endrepeat
        rts
@blank: lda     tabh
        .repeat 8, L
        sta     a:L*LINE_B,x
        sta     a:L*LINE_B+2,x
        .endrepeat
        rts

; the four pixels of each nibble in attribute A's colours (kept in cattr):
; tabh for a letter's top lines, tabl for its foot
tabs:   sta     cattr
        and     #$F0
        lsr
        lsr
        lsr
        tax
        lda     four,x
        sta     T1              ; the ground
        lda     cattr
        and     #$0F
        asl
        tax
        lda     four,x
        eor     T1
        sta     T2
        ldy     #30
:       lda     masks,y
        and     T2
        eor     T1
        sta     tabh,y
        dey
        dey
        bpl     :-
        lda     hudf
        beq     @foot
        cpx     #1*2            ; the HUD's inks have a foot of their own
        bne     :+
        ldx     #12*2
:       cpx     #13*2
        bne     @foot
        ldx     #14*2
@foot:  lda     four,x
        eor     T1
        sta     T2
        ldy     #30
:       lda     masks,y
        and     T2
        eor     T1
        sta     tabl,y
        dey
        dey
        bpl     :-
        rts

        .segment "B1DATA"
four:   .word   $0000, $1111, $2222, $3333, $4444, $5555, $6666, $7777
        .word   $8888, $9999, $AAAA, $BBBB, $CCCC, $DDDD, $EEEE, $FFFF
masks:  .word   $0000, $0F00, $F000, $FF00, $000F, $0F0F, $F00F, $FF0F
        .word   $00F0, $0FF0, $F0F0, $FFF0, $00FF, $0FFF, $F0FF, $FFFF
        .segment "B1CODE"

.ifdef MENU
; ---- the title: packed (ZX0, version 1) in bank 0; the screen's memory whole ----
ZOFF    = T0
ZLEN    = T1
ZBITS   = T2
title:  ldx     #title_zx0
        ldy     #SCREEN
        lda     #1
        sta     ZOFF
        lda     #$80
        sta     ZBITS
@lits:  jsr     gamma           ; bytes as they are
        A8
:       lda     f:$000000,x
        inx
        sta     a:0,y
        iny
        A16                     ; (keeps the flags dec sets)
        dec     ZLEN
        A8
        bne     :-
        A16
        jsr     bit1
        bcs     @far
        jsr     gamma           ; from as far back as the last
@copy:  phx
        tya
        sec
        sbc     ZOFF
        tax
        A8
:       lda     a:0,x
        inx
        sta     a:0,y
        iny
        A16
        dec     ZLEN
        A8
        bne     :-
        A16
        jsr     vpoll
        plx
        jsr     bit1
        bcc     @lits
@far:   jsr     gamma           ; from somewhere new
        lda     ZLEN
        cmp     #256
        beq     @end
        xba                     ; x 128
        lsr
        sta     ZOFF
        lda     f:$000000,x
        inx
        and     #$FF
        lsr                     ; its last bit is the length's first
        php
        eor     #$FFFF
        sec
        adc     ZOFF
        sta     ZOFF
        lda     #1
        sta     ZLEN
        plp
        jsr     more
        inc     ZLEN
        bra     @copy
@end:   rts
gamma:  lda     #1              ; a number: (0, a bit) again and again, then 1
        sta     ZLEN
again:  jsr     bit1
more:   bcs     gdone
        jsr     bit1
        rol     ZLEN
        bra     again
gdone:  rts
bit1:   A8                      ; the next bit in the carry
        asl     ZBITS
        bne     :+
        lda     f:$000000,x
        inx
        rol
        sta     ZBITS
:       A16
        rts
.else
; ==== the field ===================================================================

; value A (PX_*) is what is drawn
setval: and     #3
        asl
        tax
        lda     vbase,x
        sta     VBASE
        lda     hmask,x
        sta     HMASK
        rts
        .segment "B1DATA"
vbase:  .addr   a_zero, a_sky, a_dirt, a_ones
hmask:  .word   0, $FF, $FF, 0
        .segment "B1CODE"

; line YR: its address, the pattern's on it
lineat: lda     YR
        asl
        tax
        lda     rowad,x
        sta     LN
        ldx     YR
        lda     a_hob,x
        and     HMASK
        clc
        adc     VBASE
        sta     PL
        rts

; ---- a run of a line, x from XA to XB (both in it, on the field) ----
WS      = G0                    ; its whole bytes: the first,
WC      = G1                    ; the words of them,
WO      = G2                    ; the odd one (or -1)
JV      = G3                    ; where `fill` or `copy` begins

; XA, XB into bytes and masks, for `whole` or `some` on any line
edges:  lda     #$FF
        sta     ML
        lda     XA
        lsr
        sta     BA
        sta     WS
        bcc     :+
        lda     #$0F
        sta     ML
        inc     WS
:       lda     #$FF
        sta     MR
        lda     XB
        lsr
        sta     BB
        inc
        sta     T1              ; past the last whole byte
        bcs     :+
        lda     #$F0
        sta     MR
        dec     T1
:       lda     #$FFFF
        sta     WO
        stz     WC
        lda     T1
        sec
        sbc     WS
        beq     @none
        bcc     @none
        lsr
        sta     WC
        bcc     :+
        lda     T1
        dec
        sta     WO
:       lda     WC              ; `fill` is 3 bytes a word, `copy` 6
        asl
        ldx     HMASK
        beq     :+
        asl
        clc
        adc     WC
        adc     WC
        sta     T1
        lda     #copyend
        sec
        sbc     T1
        sta     JV
        rts
:       clc
        adc     WC
        sta     T1
        lda     #fillend
        sec
        sbc     T1
        sta     JV
@none:  rts

; all of it the value
whole:  lda     BA
        cmp     BB
        bne     @two
        tax
        lda     ML
        and     MR
        jmp     rmw
@two:   lda     ML
        cmp     #$FF
        beq     :+
        ldx     BA
        jsr     rmw
:       lda     MR
        cmp     #$FF
        beq     :+
        ldx     BB
        jsr     rmw
:       ldx     WO
        bmi     :+
        lda     #$FF
        jsr     rmw
:       lda     WC
        beq     @out
        asl                     ; so that the last word is fill's last
        clc
        adc     WS
        sec
        sbc     #160
        pha
        clc
        adc     PL
        tay
        pla
        clc
        adc     LN
        tax
        lda     (VBASE)
        jmp     (JV)            ; (its address is in bank 0)
@out:   rts

fill:
        .repeat 80, I
        sta     a:I*2,x
        .endrepeat
fillend:
        rts
copy:
        .repeat 80, I
        lda     a:I*2,y
        sta     a:I*2,x
        .endrepeat
copyend:
        rts

; byte X of the line: its pixels in mask A
rmw:    sta     MK
        txa
        clc
        adc     PL
        tay
        txa
        clc
        adc     LN
        tax
rmw1:   A8                      ; (X the screen's, Y the pattern's)
        lda     a:0,y
        eor     a:0,x
        and     MK
        eor     a:0,x
        sta     a:0,x
        A16
        rts

; only its pixels that table MT says
some:   lda     PL
        sec
        sbc     LN
        sta     T1              ; from the screen's byte to the pattern's
        lda     LN
        clc
        adc     BB
        sta     T2
        lda     LN
        clc
        adc     BA
        tax
        lda     ML
        cpx     T2
        bne     :+
        and     MR
        jmp     @byte
:       jsr     @byte
        inx
@mid:   cpx     T2
        bcs     @last
        lda     a:0,x           ; (a word of plain sky, or of fire: as it is)
        cmp     (VBASE)
        beq     @skip
        and     #$FF
        tay
        lda     (MT),y
        and     #$FF
        beq     @next
        jsr     @these
@next:  inx
        bra     @mid
@skip:  inx
        inx
        bra     @mid
@last:  ldx     T2
        lda     MR
@byte:  sta     MK
        lda     a:0,x
        and     #$FF
        tay
        lda     (MT),y
        and     MK
        beq     @none
@these: sta     MK
        txa
        clc
        adc     T1
        tay
        A8
        lda     a:0,y
        eor     a:0,x
        and     MK
        eor     a:0,x
        sta     a:0,x
        A16
@none:  rts

; XA, XB (signed) cut to the field; carry set: nothing is left
clip:   lda     XB
        bmi     @out
        cmp     #FW
        bcc     :+
        lda     #FW-1
        sta     XB
:       lda     XA
        bpl     :+
        lda     #0
        sta     XA
:       cmp     XB
        beq     @in
        bcs     @out
@in:    clc
        rts
@out:   sec
        rts

; void fld_hspan(void): line _fy, x from _fx to _fx1: _fv
hspan:  lda     _fy
        cmp     #FLINES
        bcs     @out
        sta     YR
        lda     _fx
        sta     XA
        lda     _fx1
        sta     XB
        jsr     clip
        bcs     @out
        lda     _fv
        jsr     setval
        jsr     edges
        jsr     lineat
        jmp     whole
@out:   rts

; the field all sky
fclear: lda     #PX_SKY
        jsr     setval
        stz     XA
        lda     #FW-1
        sta     XB
        jsr     edges
        stz     YR
:       jsr     lineat
        jsr     whole
        jsr     vpoll
        inc     YR
        lda     YR
        cmp     #FLINES
        bcc     :-
        rts

; ---- void fld_ellipse(void) ----
; at (_ex, _ey), radii _erx, _ery: row dy is _erx * q32[i] / 64 to each
; side, i = dy * 32 / _ery stepped without dividing (every client's). _emode:
; 0 all of it _fv, 1 its sky, 2 its fire sky
ellipse:
        lda     _emode
        and     #$FF
        sta     mode
        ldx     mode
        cpx     #2
        lda     _fv
        ldy     #m_sky
        bcc     :+
        lda     #PX_SKY
        ldy     #m_fx
:       sty     MT
        jsr     setval
        lda     _erx
        and     #$FF
        sta     erx
        lda     _ery
        and     #$FF
        bne     :+
        inc
:       sta     ery
        lsr
        sta     E2              ; the rounding
        stz     E0              ; dy
        stz     E1              ; i
@width: ldx     E1              ; hw = (erx * q32[i] + 32) >> 6
        lda     a_q32,x
        and     #$FF
        sta     T0
        lda     #32
        ldy     erx
        sty     T1
@mul:   lsr     T1
        bcc     :+
        clc
        adc     T0
:       asl     T0
        ldy     T1
        bne     @mul
        lsr
        lsr
        lsr
        lsr
        lsr
        lsr
        sta     T0
        lda     _ex
        sec
        sbc     T0
        sta     XA
        lda     _ex
        clc
        adc     T0
        sta     XB
        jsr     clip
        lda     #0
        rol
        sta     gone            ; this width is all off the field
        bne     @row
        jsr     edges
@row:   lda     gone
        bne     @step
        lda     _ey
        sec
        sbc     E0
        jsr     erow
        lda     E0
        beq     @step
        clc
        adc     _ey
        jsr     erow
@step:  lda     E0
        cmp     ery
        bcs     @out
        inc     E0
        and     #7
        bne     :+
        jsr     vpoll
:       lda     E2
        clc
        adc     #32
        sta     E2
        ldy     E1
@i:     cmp     ery
        bcc     @moved
        sbc     ery
        sta     E2
        cpy     #32
        bcs     @i
        iny
        bra     @i
@moved: cpy     E1
        beq     @row
        sty     E1
        jmp     @width
@out:   rts

erow:   cmp     #FLINES
        bcs     @out
        sta     YR
        jsr     lineat
        lda     mode
        bne     :+
        jmp     whole
:       jmp     some
@out:   rts

; ---- void fld_cols(void) ----
; _fld_n TERRAIN entries from _fent, columns from _fx: sky, and dirt from its
; top down ($F0: none), or $F0 + n spans of it, each a top and an end. Two
; plain columns that share their bytes go together. _fx and _fent move on.
TOP0    = XA
TOP1    = XB

cols:   lda     _fld_n
        bne     :+
        rts
:       jsr     vpoll
        lda     _fx
        cmp     #FW
        bcc     :+
        rts
:       lsr
        sta     BA
        lda     #$F0
        bcc     :+
        lda     #$0F
:       sta     ML              ; this column's nibble
        ldx     _fent
        lda     f:$000000,x
        and     #$FF
        cmp     #$F1
        bcs     @spans
        jsr     top
        sta     TOP0
        lda     ML
        cmp     #$F0
        bne     @one
        lda     _fld_n
        cmp     #2
        bcc     @one
        lda     f:$000001,x
        and     #$FF
        cmp     #$F1
        bcs     @one
        jsr     top
        sta     TOP1
        jsr     pair
        lda     #2
        ldx     #2
        bra     @on
@one:   lda     #PX_SKY
        ldy     TOP0
        ldx     #0
        jsr     seg
        lda     #PX_DIRT
        ldx     TOP0
        ldy     #FLINES
        jsr     seg
        lda     #1
        ldx     #1
        bra     @on
@spans: and     #$0F
        sta     E2              ; spans left
        asl
        inc
        pha                     ; the entry's length
        stz     XA              ; the row reached
        stx     XB
@span:  ldx     XB
        inx
        lda     f:$000000,x
        jsr     top0
        tay
        ldx     XA
        lda     #PX_SKY
        jsr     seg
        ldx     XB
        inx
        lda     f:$000000,x
        jsr     top0
        pha
        inx
        stx     XB
        lda     f:$000000,x
        jsr     top0
        sta     XA
        tay
        plx
        lda     #PX_DIRT
        jsr     seg
        dec     E2
        bne     @span
        ldx     XA
        ldy     #FLINES
        lda     #PX_SKY
        jsr     seg
        pla
        ldx     #1
@on:    clc                     ; A bytes, X columns on
        adc     _fent
        sta     _fent
        txa
        clc
        adc     _fx
        sta     _fx
        stx     T0
        lda     _fld_n
        sec
        sbc     T0
        sta     _fld_n
        jmp     cols

top0:   and     #$FF
top:    cmp     #FLINES+1
        bcc     :+
        lda     #FLINES
:       rts

; columns TOP0 and TOP1 of byte BA
pair:   lda     #$FF
        sta     ML
        lda     TOP0            ; the higher, the lower; whose sky goes on
        ldy     TOP1
        ldx     #$0F
        cmp     TOP1
        bcc     :+
        lda     TOP1
        ldy     TOP0
        ldx     #$F0
:       sta     E2
        sty     MR
        phx
        tay
        ldx     #0
        lda     #PX_SKY
        jsr     seg
        pla
        sta     ML
        ldx     E2
        ldy     MR
        lda     #PX_SKY
        jsr     seg
        lda     ML
        eor     #$FF
        sta     ML
        ldx     E2
        ldy     MR
        lda     #PX_DIRT
        jsr     seg
        lda     #$FF
        sta     ML
        ldx     MR
        ldy     #FLINES
        lda     #PX_DIRT
        ; (on into seg)

; byte BA's pixels in mask ML, lines X to Y - 1: value A
seg:    stx     E0
        sty     E1
        cpx     E1
        bcs     @out
        jsr     setval
        lda     VBASE
        clc
        adc     BA
        sta     T1
        lda     E0
        asl
        tax
        lda     rowad,x
        clc
        adc     BA
        tax
        lda     ML
        cmp     #$FF
        beq     @all
        clc
@some:  ldy     E0
        lda     a_hob,y
        and     HMASK
        adc     T1
        tay
        A8
        lda     a:0,y
        eor     a:0,x
        and     ML
        eor     a:0,x
        sta     a:0,x
        A16
        txa
        adc     #LINE_B
        tax
        inc     E0
        lda     E0
        cmp     E1
        bcc     @some
@out:   rts
@all:   clc
@byte:  ldy     E0
        lda     a_hob,y
        and     HMASK
        adc     T1
        tay
        A8
        lda     a:0,y
        sta     a:0,x
        A16
        txa
        adc     #LINE_B
        tax
        inc     E0
        lda     E0
        cmp     E1
        bcc     @byte
        rts

; ---- void fld_dots(void) ----
; the shape at (_fx, _fy): _fent its count, then (dx, dy) pairs. _fold $FF:
; each pixel colour _fv; else each that is a tank's is sky again
dots:   lda     #PX_SKY
        jsr     setval
        lda     _fv
        and     #$0F
        sta     T2
        asl
        asl
        asl
        asl
        ora     T2
        sta     T2
        ldx     _fent
        lda     f:$000000,x
        and     #$FF
        sta     E0
        beq     @out
        inx
@dot:   lda     f:$000000,x
        inx
        inx
        stx     E1
        sta     T0
        and     #$FF
        bit     #$80
        beq     :+
        ora     #$FF00
:       clc
        adc     _fx
        cmp     #FW
        bcs     @next
        lsr
        sta     BA
        lda     #$F0
        bcc     :+
        lda     #$0F
:       sta     MK
        lda     T0
        xba
        and     #$FF
        bit     #$80
        beq     :+
        ora     #$FF00
:       clc
        adc     _fy
        cmp     #FLINES
        bcs     @next
        sta     YR
        lda     _fold
        and     #$FF
        cmp     #$FF
        bne     @off
        lda     YR
        asl
        tax
        lda     rowad,x
        clc
        adc     BA
        tax
        A8
        lda     T2
        eor     a:0,x
        and     MK
        eor     a:0,x
        sta     a:0,x
        A16
@next:  ldx     E1
        dec     E0
        bne     @dot
@out:   rts
@off:   jsr     lineat
        lda     LN
        clc
        adc     BA
        tax
        lda     a:0,x
        and     MK
        ldy     MK
        cpy     #$F0
        bne     :+
        lsr
        lsr
        lsr
        lsr
:       cmp     #11
        bcs     @next
        lda     PL
        clc
        adc     BA
        tay
        jsr     rmw1
        bra     @next

; ---- the balloon ----
; the box at line G0, byte G1, G2 bytes (even) by G3 lines: kept, or (G4)
; put back
keep:   lda     G0
        asl
        tax
        lda     rowad,x
        clc
        adc     G1
        tay
        ldx     #0
@line:  lda     G2
        sta     T0
        phy
@word:  lda     G4
        bne     @back
        lda     a:0,y
        sta     f:kbuf,x
        bra     @on
@back:  lda     f:kbuf,x
        sta     a:0,y
@on:    inx
        inx
        iny
        iny
        dec     T0
        dec     T0
        bne     @word
        pla
        clc
        adc     #LINE_B
        tay
        dec     G3
        bne     @line
        rts

; G3 characters from G1 (bank 0), white on black, at line G0, byte G4
bline:  stz     hudf
        lda     G0
        asl
        tax
        lda     rowad,x
        clc
        adc     G4
        sta     DST
@char:  ldx     G1
        lda     f:$000000,x
        and     #$7F
        ora     #$0100          ; (ground 0, ink 1)
        sta     T0
        jsr     cell
        inc     G1
        lda     DST
        clc
        adc     #4
        sta     DST
        dec     G3
        bne     @char
        rts

; ---- the field's screen and its colours -----------------------------------------
; under the field: the HUD's lines its ground, no cell drawn; every line's
; palette
fhud:   ldx     #24*LINE_B-2
        lda     #$BBBB
:       sta     a:SCREEN+FLINES*LINE_B,x
        dex
        dex
        bpl     :-
        ldx     #3*COLS*2-2
        lda     #BLANKH
:       sta     want+HUD_ROW*COLS*2,x
        sta     shown+HUD_ROW*COLS*2,x
        dex
        dex
        bpl     :-
        ldx     #4
        lda     #LK_HUD
:       sta     look+HUD_ROW*2,x
        sta     slook+HUD_ROW*2,x
        dex
        dex
        bpl     :-
        ldx     #0
:       lda     a_fline,x
        sta     SCB,x
        inx
        inx
        cpx     #FLINES
        bne     :-
        lda     #$0F0F
:       sta     SCB,x
        inx
        inx
        cpx     #200
        bne     :-
        rts

; the 16 palettes for sky G0, dirt G1, the fire's phase G2; G3: all white
; but the tanks and the fire (a flash)
fpal:   lda     G0              ; x 60: a table each
        jsr     x60
        clc
        adc     #a_skyp
        sta     T0
        lda     G1
        jsr     x60
        clc
        adc     #a_dirtp
        sta     T1
        ldx     #PALS
        ldy     #0
@pal:   phy
        ldy     #0
:       lda     a_seats,y
        sta     a:0,x
        inx
        inx
        iny
        iny
        cpy     #22
        bne     :-
        ply
        lda     G3
        beq     @look
        lda     #$0FFF
        sta     a:0,x
        sta     a:2,x
        sta     a:4,x
        sta     a:6,x
        bra     @on
@look:  lda     (T0),y
        sta     a:0,x
        lda     (T1),y
        sta     a:4,x
        iny
        iny
        lda     (T0),y
        sta     a:2,x
        lda     (T1),y
        sta     a:6,x
        dey
        dey
@on:    txa
        clc
        adc     #10
        tax
        iny
        iny
        iny
        iny
        cpy     #60
        bne     @pal
        ldy     #0
:       lda     a_hud,y
        sta     a:0,x
        inx
        inx
        iny
        iny
        cpy     #32
        bne     :-
        ; (on into fire)

; the fire's colours at phase G2 (0-14)
fire:   lda     G2
        asl
        tay
        ldx     #0
@pal:   lda     a_fires,y
        sta     PALS+30,x
        iny                     ; (two on a palette)
        iny
        iny
        iny
        cpy     #30
        bcc     :+
        tya
        sbc     #30
        tay
:       txa
        clc
        adc     #32
        tax
        cpx     #15*32
        bne     @pal
        rts

x60:    asl
        asl
        sta     T2
        asl
        asl
        asl
        asl
        sec
        sbc     T2
        rts
.endif

        .segment "B1BSS"
want:   .res    ROWS*COLS*2
look:   .res    ROWS*2
        .segment "B1BSS2"
shown:  .res    ROWS*COLS*2
slook:  .res    ROWS*2
dirty:  .res    ROWS*2
rowad:  .res    400
tabh:   .res    32
tabl:   .res    32
cattr:  .res    2
hudf:   .res    2
.ifndef MENU
m_sky:  .res    256
m_fx:   .res    256
mode:   .res    2
erx:    .res    2
ery:    .res    2
gone:   .res    2
.endif

.ifndef MENU
        .bss                    ; (bank 0's)
kbuf:   .res    1600
.endif
