;
; fld.s -- the field's store on the Challenger 1P, and its picture: the
; character ROM's glyphs, a screen cell for a few of the field's pixels
; (tools/osi/mklook_osi.py made the look; Checkpoint 1 chose it).
;
; The store is two bit planes, dirt and fire, each a byte for 8 rows of a
; column (bit n row n of the 8, bit 0 the top), band by band: plane +
; band * 48 + x. A pixel is sky (neither), dirt or fire (PX_SKY 1, PX_DIRT
; 2, PX_FX 3: field.h); the tanks are never in it (field.c draws them over
; their cells). The same API as the Apple II's and the Atari's fld.s, so the
; 6502 player (src/6502) draws through it unchanged; the arguments are in
; zero page.
;
; 24x24 (OSI_LAYOUT 24): the field 48x42, a cell 2x2 pixels (24x21 cells,
; the ROM's quadrant blocks); 48x12: 48x80, a cell a column of 8 (48x10
; cells, its eighth fills). A changed pixel marks its cell's column in its
; band (db, bf); fld_render draws the marked ones: a cell's glyph is
; celltab.inc's for its pixels, its 630 colour the "fringe" rule (dirt in
; the band's dirt colour, the rest of its cell a dim shade of it; sky in
; the band's sky colour; fire red or yellow, over its cell), a cell under
; a tank or the balloon (ob) left to field.c.
;
; What the resident code calls is resident (the CODE segment): a column
; from a TERRAIN (net.c, while the text screens' overlay may be in), the
; marks. The rest is in the FIELD overlay (src/osic1p/ovl.s).
;
        .exportzp _fx, _fy, _fx1, _fv, _fold, _fent, _ex, _ey, _erx, _ery, _emode
        .exportzp _fld_x := _fx, _fld_y := _fy, _fld_x1 := _fx1, _fld_v := _fv, _fld_old := _fold
        .exportzp _fld_ent := _fent, _fld_ex := _ex, _fld_ey := _ey, _fld_erx := _erx
        .exportzp _fld_ery := _ery, _fld_emode := _emode    ; (C's names: field.c)
        .export _fld_init, _fld_clear, _fld_col
        .export _fld_plot, _fld_get, _fld_swap, _fld_hspan, _fld_ellipse
        .export _fld_render, _fld_dirty, _fld_markall
        .export _fld_ob, _fld_skyc, _fld_dirtc, _fld_firec, _fld_star, _fld_mono
        .export _fld_pd := pd, _fld_pf := pf    ; (the rigs read the store)
        .export _fld_vrlo := vrowlo, _fld_vrhi := vrowhi, _fld_band := cband
        .export _fld_obrow := obrow, _fld_bitm := bitm
        .import _osi_ms, _osi_color

PX_SKY  = 1
PX_DIRT = 2
PX_FX   = 3
FW      = 48
.if OSI_LAYOUT = 48
FH      = 80
NB      = 10                    ; bands of 8 rows
DCOLS   = 48                    ; cell columns (a band's marks)
CROWS   = 10                    ; cell rows
VFIRST  = $D08B
VSTRIDE = 64
.else
FH      = 42
NB      = 6
DCOLS   = 24
CROWS   = 21
VFIRST  = $D085
VSTRIDE = 32
.endif
DBYTES  = DCOLS / 8             ; a band's mark bytes
PSZ     = FW * NB               ; a plane
CRAM    = $0400                 ; the 630's colour: the screen's address + $400
BLANK   = $20
FULL    = $A1
CHECKER = $BB
STAR    = $2E

.segment "ZEROPAGE"
_fx:    .res 2          ; x (int16)
_fy:    .res 2          ; y (int16)
_fx1:   .res 2          ; a span's last x
_fv:    .res 1          ; the value, 1-3
_fold:  .res 1          ; fld_swap: the value to replace
_fent:  .res 2          ; fld_col: the column entry
_ex:    .res 2          ; fld_ellipse: the centre,
_ey:    .res 2
_erx:   .res 1          ; the radii,
_ery:   .res 1
_emode: .res 1          ; 0 all fv, 1 sky becomes fv, 2 fire becomes sky
pdp:    .res 2          ; the pixel's band in the dirt plane,
pfp:    .res 2          ;  in the fire plane
vp:     .res 2          ; fld_render: a cell row's screen

.segment "BSS"
pd:     .res PSZ        ; the dirt plane
pf:     .res PSZ        ; the fire plane
db:     .res NB * DBYTES        ; marked cell columns, band by band
bf:     .res NB                 ; a band has marks
_fld_ob:    .res CROWS * DBYTES ; cells field.c draws (a tank, the balloon): left alone
_fld_skyc:  .res CROWS          ; a cell row's colours: its sky's,
_fld_dirtc: .res CROWS          ;  its dirt's,
_fld_firec: .res CROWS          ;  its fire's
_fld_star:  .res CROWS          ; the column of a row's star ($FF none)
_fld_mono:  .res 1              ; no colour: the fire a checkerboard
cb:     .res NB         ; fld_col: the column's dirt, band by band
pbit:   .res 1          ; the pixel's bit, and not it
nbit:   .res 1
band:   .res 1
r0:     .res 1          ; a run's rows
r1:     .res 1
len:    .res 1
nsp:    .res 1
ys:     .res 1
; fld_ellipse's
ft:     .res 1
ft2:    .res 1
edy:    .res 1
ei:     .res 1
erem:   .res 1
ehw:    .res 2
; fld_render's
cx:     .res 1
cy:     .res 1
cyend:  .res 1
cb_i:   .res 1
cb_m:   .res 1
cd:     .res 1          ; the cell's dirt, fire
cf:     .res 1
ccol:   .res 1          ; its colour

.segment "RODATA"
bitm:   .byte $01, $02, $04, $08, $10, $20, $40, $80
pdlo:
.repeat NB, I
        .byte <(pd + I * FW)
.endrep
pdhi:
.repeat NB, I
        .byte >(pd + I * FW)
.endrep
pflo:
.repeat NB, I
        .byte <(pf + I * FW)
.endrep
pfhi:
.repeat NB, I
        .byte >(pf + I * FW)
.endrep
dboff:
.repeat NB, I
        .byte I * DBYTES
.endrep

.segment "CODE"

; ---- the resident part: the store's start, its columns, the marks ------

; void fld_init(void)
_fld_init:
        lda     #0
        sta     _fld_mono
        rts

; void fld_clear(void): all sky, every cell marked
_fld_clear:
        lda     #0
        ldx     #0
@l:     sta     pd,x
        sta     pf,x
        sta     pd + PSZ - 256,x        ; (PSZ is 288 or 480: two overlapping passes)
        sta     pf + PSZ - 256,x
        inx
        bne     @l
        ; (on into fld_markall)

; void fld_markall(void): every cell to be drawn again
_fld_markall:
        ldx     #NB * DBYTES - 1
        lda     #$FF
@m:     sta     db,x
        dex
        bpl     @m
        ldx     #NB - 1
@b:     sta     bf,x
        dex
        bpl     @b
        rts

; Mark the cell column of pixel column _fx in band `band`. Clobbers A, X, Y.
mark:   lda     _fx
.if DCOLS = 24
        lsr     a
.endif
        pha
        lsr     a
        lsr     a
        lsr     a
        ldy     band
        clc
        adc     dboff,y
        tay
        pla
        and     #7
        tax
        lda     bitm,x
        ora     db,y
        sta     db,y
        ldy     band
        lda     #$FF
        sta     bf,y
        rts

; void fld_dirty(void): cell (fx, fy) to be drawn again (its column in its
; band: on the 24x24, the four cells of the band in that column)
_fld_dirty:
        lda     _fy
.if DCOLS = 24
        lsr     a               ; (cell row 4b..4b+3 is band b)
        lsr     a
        sta     band
        lda     _fx
        asl     a               ; (a pixel column of the cell)
.else
        sta     band
        lda     _fx
.endif
        pha
        lda     _fx
        sta     ft
        pla
        sta     _fx
        jsr     mark
        lda     ft
        sta     _fx
        rts

; In the field? Carry clear: pdp, pfp the pixel's band, Y its column, bit
; its bit (nbit not), band its band.
at:     lda     _fx+1
        bne     @out
        lda     _fx
        cmp     #FW
        bcs     @out
        lda     _fy+1
        bne     @out
        lda     _fy
        cmp     #FH
        bcs     @out
        and     #7
        tax
        lda     bitm,x
        sta     pbit
        eor     #$FF
        sta     nbit
        lda     _fy
        lsr     a
        lsr     a
        lsr     a
        sta     band
        tax
        lda     pdlo,x
        sta     pdp
        lda     pdhi,x
        sta     pdp+1
        lda     pflo,x
        sta     pfp
        lda     pfhi,x
        sta     pfp+1
        ldy     _fx
        clc
        rts
@out:   sec
        rts

; uint8_t fld_col(void): column fx becomes the TERRAIN entry at fent (sky,
; dirt; the fire in it gone); returns the entry's length
_fld_col:
        ldx     #NB - 1
        lda     #0
@z:     sta     cb,x
        dex
        bpl     @z
        ldy     #0
        lda     (_fent),y
        cmp     #$F0
        beq     @empty
        bcs     @spans
        sta     r0              ; one plain column: dirt from its top down
        lda     #FH
        sta     r1
        jsr     dirtrun
@empty: lda     #1
        sta     len
        bne     @write
@spans: and     #$0F
        sta     nsp
        asl     a
        sec
        adc     #0              ; 1 + 2n: the entry's length
        sta     len
        ldy     #1
@sp:    lda     (_fent),y       ; dirt from top to end
        sta     r0
        iny
        lda     (_fent),y
        sta     r1
        iny
        sty     ys
        jsr     dirtrun
        ldy     ys
        dec     nsp
        bne     @sp
@write: lda     _fx+1           ; (off the field: nothing to write)
        bne     @done
        lda     _fx
        cmp     #FW
        bcs     @done
        lda     #0
        sta     band
@band:  ldx     band
        lda     pdlo,x
        sta     pdp
        lda     pdhi,x
        sta     pdp+1
        lda     pflo,x
        sta     pfp
        lda     pfhi,x
        sta     pfp+1
        ldy     _fx
        lda     (pfp),y
        bne     @chg
        lda     (pdp),y
        cmp     cb,x
        beq     @same
@chg:   lda     #0
        sta     (pfp),y
        lda     cb,x
        sta     (pdp),y
        jsr     mark
@same:  inc     band
        lda     band
        cmp     #NB
        bne     @band
@done:  jsr     _osi_ms         ; (the clock: a whole field is 48 of these)
        lda     len
        ldx     #0
        rts

; rows r0..r1-1 into cb as dirt (r1 clipped to the field)
dirtrun:
        lda     r1
        cmp     #FH + 1
        bcc     @l
        lda     #FH
        sta     r1
@l:     lda     r0
        cmp     r1
        bcs     @x
        and     #7
        tax
        lda     r0
        lsr     a
        lsr     a
        lsr     a
        tay
        lda     bitm,x
        ora     cb,y
        sta     cb,y
        inc     r0
        bne     @l
@x:     rts

; ---- the FIELD overlay's part ---------------------------------------------

.segment "OVFCODE"

; A = the pixel at Y of pdp/pfp (1 sky, 2 dirt, 3 fire)
pget:   lda     (pfp),y
        and     pbit
        bne     @fx
        lda     (pdp),y
        and     pbit
        bne     @d
        lda     #PX_SKY
        rts
@d:     lda     #PX_DIRT
        rts
@fx:    lda     #PX_FX
        rts

; the pixel at Y of pdp/pfp = fv, its cell marked if it changed
put:    jsr     pget
        cmp     _fv
        beq     @x
        lda     (pfp),y
        and     nbit
        ldx     _fv
        cpx     #PX_FX
        bne     :+
        ora     pbit
:       sta     (pfp),y
        lda     (pdp),y
        and     nbit
        cpx     #PX_DIRT
        bne     :+
        ora     pbit
:       sta     (pdp),y
        jmp     mark
@x:     rts

; void fld_plot(void): pixel (fx, fy) = fv
_fld_plot:
        jsr     at
        bcs     @x
        jmp     put
@x:     rts

; uint8_t fld_get(void): pixel (fx, fy); sky off the field
_fld_get:
        jsr     at
        bcs     @sky
        jsr     pget
        ldx     #0
        rts
@sky:   lda     #PX_SKY
        ldx     #0
        rts

; void fld_swap(void): pixel (fx, fy) = fv if it is fold
_fld_swap:
        jsr     at
        bcs     @x
        jsr     pget
        cmp     _fold
        bne     @x
        jmp     put
@x:     rts

; void fld_hspan(void): row fy, x from fx to fx1 (both in) = fv, clipped
_fld_hspan:
        lda     _fx+1           ; x0 < 0: 0
        bpl     @c0
        lda     #0
        sta     _fx
        sta     _fx+1
@c0:    bne     @x              ; x0 >= 256
        lda     _fx1+1
        bmi     @x              ; x1 < 0
        bne     @c1
        lda     _fx1
        cmp     #FW
        bcc     @l
@c1:    lda     #FW - 1
        sta     _fx1
        lda     #0
        sta     _fx1+1
@l:     lda     _fx
        cmp     #FW
        bcs     @x
        cmp     _fx1
        beq     @go
        bcs     @x
@go:    jsr     _fld_plot
        inc     _fx
        bne     @l
@x:     rts

; void fld_ellipse(void): the ellipse at (ex, ey), radii erx, ery (the
; Atari's and the Apple II's: row dy is erx * q32[i] / 64 to each side,
; i = dy*32/ery stepped without dividing)
_fld_ellipse:
        lda     _ery
        bne     @r
        inc     _ery
@r:     lsr
        sta     erem            ; ery / 2: the rounding
        lda     #0
        sta     edy
        sta     ei
@row:   ldx     ei              ; hw = (erx * q32[i] + 32) >> 6
        lda     q32,x
        sta     ft
        lda     #0
        sta     ehw
        sta     ehw+1
        lda     _erx
        sta     ft2
        ldx     #8
@m:     lsr     ft2
        bcc     @ms
        clc
        lda     ehw+1
        adc     ft
        sta     ehw+1
@ms:    ror     ehw+1
        ror     ehw
        dex
        bne     @m
        clc
        lda     ehw
        adc     #32
        sta     ehw
        bcc     @sh
        inc     ehw+1
@sh:    ldx     #6
@d:     lsr     ehw+1
        ror     ehw
        dex
        bne     @d
        sec                     ; the row above: ey - dy
        lda     _ey
        sbc     edy
        sta     _fy
        lda     _ey+1
        sbc     #0
        sta     _fy+1
        jsr     erow
        lda     edy
        beq     @nx
        clc                     ; and below: ey + dy
        lda     _ey
        adc     edy
        sta     _fy
        lda     _ey+1
        adc     #0
        sta     _fy+1
        jsr     erow
@nx:    lda     edy
        cmp     _ery
        bcs     @x
        inc     edy
        clc
        lda     erem
        adc     #32
        sta     erem
@i:     lda     erem
        cmp     _ery
        bcs     :+
        jmp     @row
:       sbc     _ery
        sta     erem
        lda     ei
        cmp     #32
        bcs     @i
        inc     ei
        bne     @i
@x:     rts

; one row of the ellipse: row fy, ex - hw to ex + hw (the clock read: a big
; one is longer than TICK's lap)
erow:   jsr     _osi_ms
        sec
        lda     _ex
        sbc     ehw
        sta     _fx
        lda     _ex+1
        sbc     ehw+1
        sta     _fx+1
        clc
        lda     _ex
        adc     ehw
        sta     _fx1
        lda     _ex+1
        adc     ehw+1
        sta     _fx1+1
        lda     _emode
        bne     @px
        jmp     _fld_hspan
@px:    cmp     #1              ; pixel by pixel: only the right one changes
        bne     @m2
        lda     #PX_SKY
        sta     _fold
        bne     @l
@m2:    lda     #PX_FX
        sta     _fold
        lda     #PX_SKY
        sta     _fv
@l:     lda     _fx+1           ; for fx up to fx1 (in the field)
        bmi     @nxt
        bne     @y
        lda     _fx
        cmp     #FW
        bcs     @y
        lda     _fx1+1
        bmi     @y
        bne     @go
        lda     _fx
        cmp     _fx1
        beq     @go
        bcs     @y
@go:    jsr     _fld_swap
@nxt:   inc     _fx
        bne     @l
        inc     _fx+1
        jmp     @l
@y:     rts

; a quarter circle: q32[i] = 64 sqrt(1 - (i/32)^2)
q32:    .byte   64, 64, 64, 63, 63, 62, 62, 61, 60, 59, 57, 56, 54, 53, 51, 49
        .byte   46, 44, 41, 38, 35, 32, 28, 24, 20, 15, 10, 5, 0, 0, 0, 0, 0

; ---- the picture ------------------------------------------------------------

; void fld_render(void): the marked cells drawn
_fld_render:
        lda     #0
        sta     band
@band:  ldx     band
        lda     bf,x
        beq     @nb
        lda     #0
        sta     bf,x
        lda     dboff,x
        sta     cb_i
@byte:  ldy     cb_i
        lda     db,y
        beq     @nby
        sta     cb_m
        lda     #0
        sta     db,y
        lda     cb_i            ; the byte's first cell column
        ldx     band
        sec
        sbc     dboff,x
        asl     a
        asl     a
        asl     a
        sta     cx
@bit:   lsr     cb_m
        bcc     @nbit
        jsr     column
@nbit:  inc     cx
        lda     cb_m
        bne     @bit
@nby:   inc     cb_i
        ldx     band
        lda     cb_i
        sec
        sbc     dboff,x
        cmp     #DBYTES
        bne     @byte
@nb:    inc     band
        lda     band
        cmp     #NB
        bne     @band
        rts

; the cells of column cx in band `band`
column:
.if DCOLS = 24
        lda     band            ; cell rows 4b..4b+3 (not past the last)
        asl     a
        asl     a
        sta     cy
        clc
        adc     #4
        cmp     #CROWS
        bcc     :+
        lda     #CROWS
:       sta     cyend
@c:     jsr     cell
        inc     cy
        lda     cy
        cmp     cyend
        bne     @c
        rts
.else
        lda     band
        sta     cy
        jmp     cell
.endif

; cell (cx, cy): its glyph and colour
cell:   lda     cx              ; under a tank or the balloon: field.c's
        lsr     a
        lsr     a
        lsr     a
        ldx     cy
        clc
        adc     obrow,x
        tay
        lda     cx
        and     #7
        tax
        lda     bitm,x
        and     _fld_ob,y
        beq     :+
        rts
:       ldx     band
        lda     pdlo,x
        sta     pdp
        lda     pdhi,x
        sta     pdp+1
        lda     pflo,x
        sta     pfp
        lda     pfhi,x
        sta     pfp+1
.if DCOLS = 24
        ; the cell's 2x2: its two columns' bits at row pair cy & 3
        lda     cx
        asl     a
        tay
        lda     cy
        and     #3
        tax
        lda     (pdp),y
        jsr     pair
        sta     cd              ; (the left column's 2 bits)
        lda     (pfp),y
        jsr     pair
        sta     cf
        iny
        lda     (pdp),y
        jsr     pair
        asl     a
        asl     a
        ora     cd
        tax
        lda     comb,x
        sta     cd
        ldx     ft              ; (pair kept cy & 3)
        lda     (pfp),y
        jsr     pair
        asl     a
        asl     a
        ora     cf
        tax
        lda     comb,x
        sta     cf
.else
        ldy     cx
        lda     (pdp),y
        sta     cd
        lda     (pfp),y
        sta     cf
.endif
        ; the glyph and the colour
        ldx     cy
        lda     vrowlo,x
        sta     vp
        lda     vrowhi,x
        sta     vp+1
        lda     cf
        beq     @nofire
        lda     _fld_mono
        beq     @firec
        lda     cf              ; no colour: a cell half fire or more, the checkerboard
        jsr     heavy
        bcc     @firec
        lda     #CHECKER
        bne     @put0
@firec: lda     cf
        ora     cd
        tax
        lda     celtab,x
        ldx     cy
        ldy     _fld_firec,x
        jmp     @put
@nofire:
        lda     cd
        bne     @dirt
        ldx     cy              ; sky (a star, on the stars' sky)
        lda     _fld_star,x
        cmp     cx
        bne     @sky
        lda     #STAR
@put0:  ldy     #0              ; (colour 0: white on black)
        jmp     @put
@sky:   lda     #BLANK
        ldy     _fld_skyc,x
        jmp     @put
@dirt:  cmp     #FULLPAT
        bne     @edge
        lda     #FULL
        bne     @dc
@edge:  tax
        lda     celtab,x
@dc:    ldx     cy
        ldy     _fld_dirtc,x
@put:   sty     ccol
        ldy     cx
        sta     (vp),y
        lda     _osi_color
        beq     @x
        lda     vp+1            ; its colour: the screen + $400
        clc
        adc     #>CRAM
        sta     vp+1
        lda     ccol
        sta     (vp),y
@x:     rts

.if DCOLS = 24
; A's two bits at row pair X (0-3), in bits 0 (top) and 1; ft = X kept
pair:   stx     ft
        cpx     #0
        beq     @x
@s:     lsr     a
        lsr     a
        dex
        bne     @s
@x:     and     #3
        ldx     ft
        rts
; (left top, left bottom) | (right top, right bottom) << 2 -> the cell's
; pattern: bit 0 top left, 1 top right, 2 bottom left, 3 bottom right
comb:
.repeat 16, I
        .byte (I & 1) | ((I & 4) >> 1) | ((I & 2) << 1) | (I & 8)
.endrep
FULLPAT = 15
celtab  = cel2
.else
FULLPAT = $FF
celtab  = cel8
.endif

; carry set if A (a cell's fire) is half its pixels or more
heavy:  ldx     #0
@c:     lsr     a
        bcc     :+
        inx
:       cmp     #0
        bne     @c
.if DCOLS = 24
        cpx     #2
.else
        cpx     #4
.endif
        rts

; a cell row's screen row, and its first ob byte
vrowlo:
.repeat CROWS, I
        .byte <(VFIRST + I * VSTRIDE)
.endrep
vrowhi:
.repeat CROWS, I
        .byte >(VFIRST + I * VSTRIDE)
.endrep
obrow:
.repeat CROWS, I
        .byte I * DBYTES
.endrep
; a cell row's colour band (field.c: four down the field)
cband:
.repeat CROWS, I
        .byte I * 4 / CROWS
.endrep

        .include "celltab.inc"
