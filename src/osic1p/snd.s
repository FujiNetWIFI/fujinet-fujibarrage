; snd.s -- the 630 board's tone, a jiffy at a time (plat.c's clock calls
; snd_frame for each). One square wave (49152 Hz over a divisor) and no
; volume: an effect is heard over the talk's blips and the falling shell's
; whistle, and they over a tune, which goes on underneath all the same.
; The data is tools/mksfx_osi.py's: steps of two bytes, the jiffies (bit 7
; noise: the divisor stirred each jiffy) and the divisor (0 a rest); 0 ends,
; $FF and an address jumps (a tune's loop). sound.c asks.

        .export _snd_frame, _snd_start, _snd_tune_at, _snd_quiet
        .export _snd_fx, _snd_mu, _snd_wh, _snd_bl, _snd_bln
        .import _osi_board

TONE_DIV = $F7C0
TONE_CTL = $F7E0
TONE_ON  = $02

.segment "ZEROPAGE"
sp0:    .res 2                  ; a step's address

.segment "BSS"
_snd_fx:    .res 2              ; the effect's next step (0: none)
fx_left:    .res 1              ; its jiffies left (0: the next step now)
fx_div:     .res 1
fx_nz:      .res 1
_snd_mu:    .res 2              ; the tune's next step (0: none)
mu_left:    .res 1
mu_div:     .res 1
mu_nz:      .res 1
_snd_wh:    .res 1              ; the whistle's divisor (0: none)
_snd_bl:    .res 1              ; a blip's divisor, its jiffies left
_snd_bln:   .res 1
cur:        .res 1              ; the divisor sounding (0: quiet)

.segment "DATA"
rnd:        .byte $A5

.segment "CODE"

; void snd_start(const uint8_t *fx): an effect from its first step (0: none)
_snd_start:
        sta     _snd_fx
        stx     _snd_fx+1
        lda     #0
        sta     fx_left
        rts

; void snd_tune_at(const uint8_t *t): a tune from its first step
_snd_tune_at:
        sta     _snd_mu
        stx     _snd_mu+1
        lda     #0
        sta     mu_left
        rts

; void snd_quiet(void): nothing sounding now
_snd_quiet:
        lda     #0
        sta     cur
        sta     TONE_CTL
        rts

; void snd_frame(void): a jiffy
_snd_frame:
        lda     _osi_board
        bne     :+
        rts
:       jsr     mustep          ; (the tune moves on, heard or not)
        lda     _snd_fx+1
        beq     @blip
        lda     fx_left
        bne     @fxon
        lda     _snd_fx         ; the effect's next step
        sta     sp0
        lda     _snd_fx+1
        sta     sp0+1
        ldy     #0
        lda     (sp0),y
        bne     @fxs
        sta     _snd_fx         ; its end
        sta     _snd_fx+1
        beq     @blip
@fxs:   tax
        and     #$7F
        sta     fx_left
        txa
        and     #$80
        sta     fx_nz
        iny
        lda     (sp0),y
        sta     fx_div
        clc
        lda     sp0
        adc     #2
        sta     _snd_fx
        lda     sp0+1
        adc     #0
        sta     _snd_fx+1
@fxon:  dec     fx_left
        lda     fx_div
        ldx     fx_nz
        jmp     @stir
@blip:  lda     _snd_bln
        beq     @wh
        dec     _snd_bln
        lda     _snd_bl
        jmp     @out
@wh:    lda     _snd_wh
        bne     @out
        lda     mu_div
        ldx     mu_nz
@stir:  beq     @out            ; (X: noise)
        tax                     ; noise: the divisor and up to 31 more
        beq     @out
        lda     rnd
        asl     a
        bcc     :+
        eor     #$1D
:       sta     rnd
        and     #$1F
        stx     sp0
        clc
        adc     sp0
        bcc     @out
        lda     #$FF
@out:   cmp     cur
        beq     @x
        sta     cur
        tax
        beq     @off
        sta     TONE_DIV
        lda     #TONE_ON
@off:   sta     TONE_CTL
@x:     rts

; the tune's jiffy: its divisor (mu_div, mu_nz) now
mustep: lda     _snd_mu+1
        beq     @none
        lda     mu_left
        beq     @next
        dec     mu_left
        rts
@next:  lda     _snd_mu
        sta     sp0
        lda     _snd_mu+1
        sta     sp0+1
@again: ldy     #0
        lda     (sp0),y
        bne     @step
        sta     _snd_mu         ; its end
        sta     _snd_mu+1
@none:  lda     #0
        sta     mu_div
        rts
@step:  cmp     #$FF
        bne     @note
        iny                     ; a jump: on from the address after it
        lda     (sp0),y
        tax
        iny
        lda     (sp0),y
        sta     sp0+1
        stx     sp0
        jmp     @again
@note:  tax
        and     #$7F
        sta     mu_left
        dec     mu_left         ; (this jiffy is its first)
        txa
        and     #$80
        sta     mu_nz
        iny
        lda     (sp0),y
        sta     mu_div
        clc
        lda     sp0
        adc     #2
        sta     _snd_mu
        lda     sp0+1
        adc     #0
        sta     _snd_mu+1
        rts
