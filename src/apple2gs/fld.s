;
; fld.s -- the field's pixels on the IIgs, for the shared shot player
; (src/6502) and field.c: the same calls as every port's fld.s. One pixel
; at a time is done here, in emulation mode, through long pointers into
; bank 1's screen; what covers more is the engine's (engine.s).
;
; A colour number is a class: 0-10 a tank (PX_TANK), 11-12 sky, 13-14
; dirt, 15 fire. Sky and dirt take the pattern's pixel for the place.
;
        .setcpu "65816"
        .include "gs.inc"
        .export _fld_init, _fld_plot, _fld_get, _fld_swap
        .export _fld_hspan, _fld_ellipse, _fld_col, _fld_cols, _fld_dots
        .exportzp _fx, _fy, _fx1, _fv, _fent, _fold, _ex, _ey, _erx, _ery, _emode, _fld_n
        .import _gs_call, a_sky, a_dirt, a_hob

GS_HSPAN   = 30                 ; (gs.h)
GS_ELLIPSE = 32
GS_COLS    = 34
GS_DOTS    = 36

        .segment "ZEROPAGE"
_fx:    .res 2                  ; x (int16)
_fy:    .res 2                  ; y (int16)
_fx1:   .res 2                  ; a span's last x
_fv:    .res 2                  ; the value, 0-3 (fld_dots: a colour)
_fold:  .res 2                  ; fld_swap: the value to replace
_fent:  .res 2                  ; the column entries; a shape
_fld_n: .res 2                  ; how many columns
_ex:    .res 2                  ; fld_ellipse: the centre, the radii, the mode
_ey:    .res 2
_erx:   .res 1
_ery:   .res 1
_emode: .res 1
fp:     .res 3                  ; a line of the screen,
pp:     .res 3                  ; a pattern on it: bank 1's
byt:    .res 1

        .rodata
rowlo:  .repeat FLINES, I
        .byte   <(SCREEN + I * LINE_B)
        .endrepeat
rowhi:  .repeat FLINES, I
        .byte   >(SCREEN + I * LINE_B)
        .endrepeat
class:  .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3

        .code
        .a8
        .i8

; void fld_init(void)
_fld_init:
        lda     #1
        sta     fp+2
        sta     pp+2
        rts

; the pixel at (fx, fy): fp its line, Y its byte, the carry its nibble
; (set: the low one); off the field, on to `out`
.macro  AT      out
        .local  in
        ldx     _fx+1
        beq     in
        dex
        bne     out
        ldx     _fx
        cpx     #<FW
        bcs     out
in:     lda     _fy+1
        bne     out
        ldx     _fy
        cpx     #FLINES
        bcs     out
        lda     rowlo,x
        sta     fp
        lda     rowhi,x
        sta     fp+1
        lda     _fx+1
        lsr
        lda     _fx
        ror
        tay
.endmacro

; uint8_t fld_get(void): the value there; 1 (sky) off the field
.proc   _fld_get
        AT      out
        lda     [fp],y
        bcs     low
        lsr
        lsr
        lsr
        lsr
low:    and     #$0F
        tax
        lda     class,x
        ldx     #0
        rts
out:    lda     #PX_SKY
        ldx     #0
        rts
.endproc

; void fld_swap(void): fv there if it is fold
.proc   _fld_swap
        AT      out
        php
        lda     [fp],y
        bcs     low
        lsr
        lsr
        lsr
        lsr
low:    and     #$0F
        tax
        lda     class,x
        plp
        eor     _fold           ; (keeps the carry)
        beq     put
out:    rts
.endproc

; void fld_plot(void): fv there
.proc   _fld_plot
        AT      out
        jmp     put
out:    rts
.endproc

; fv at byte Y of line fp, the nibble the carry's
put:    php
        ldx     _fv
        beq     @tank
        cpx     #PX_FX
        beq     @fire
        cpx     #PX_DIRT
        ldx     _fy             ; (the carry: dirt)
        lda     f:$010000+a_hob,x
        bcs     @dirt
        clc
        adc     #<a_sky
        sta     pp
        lda     #>a_sky
        bra     @pat
@dirt:  clc
        adc     #<a_dirt
        sta     pp
        lda     #>a_dirt
@pat:   adc     #0
        sta     pp+1
        lda     [pp],y
        bra     @go
@fire:  lda     #$FF
        bra     @go
@tank:  lda     #$00
@go:    eor     [fp],y
        plp
        bcs     @low
        and     #$F0
        bra     @put
@low:   and     #$0F
@put:   eor     [fp],y
        sta     [fp],y
        rts

; ---- the engine's ----
; uint8_t fld_col(void): one column (fx, fent)
_fld_col:
        lda     #1
        sta     _fld_n
        lda     #0
        sta     _fld_n+1
; void fld_cols(void): fld_n of them
_fld_cols:
        lda     #GS_COLS
        jmp     _gs_call
_fld_hspan:
        lda     #GS_HSPAN
        jmp     _gs_call
_fld_ellipse:
        lda     #GS_ELLIPSE
        jmp     _gs_call
_fld_dots:
        lda     #GS_DOTS
        jmp     _gs_call
