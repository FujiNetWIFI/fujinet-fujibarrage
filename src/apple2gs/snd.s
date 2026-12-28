;
; snd.s -- the IIgs's sound (sound.h): its Ensoniq chip, a voice an
; oscillator (FujiBlast's driver, FujiNet Golf's way to the chip). Effects
; take three pairs of voices in turn, so a blast rings on under what comes
; after it; the client's own ticks, the whistle, the talk and a tune's two
; channels have a voice each. What they play is gen/apple2gs/gssnd.s
; (tools/apple2gs/mksnd.py has the steps' format); the clock's tick
; (gslow.s) moves each voice's volume and pitch on every sixtieth.
;
; The chip is behind the sound GLU: $C03C its control (bit 7 busy, bit 6
; its memory rather than its registers, bit 5 the address moves on, 0-3 the
; volume), $C03D the data, $C03E and $C03F the address. Its memory holds
; the five waves of 256 bytes, then 2K of noise.
;
        .setcpu "65816"
        .export _snd_init, _snd_cue, _snd_full, _snd_whistle, _snd_blip, _snd_stop, _snd_busy, _snd_tune
        .export _snd_tick, s_left, s_lo, s_hi       ; (the last three for tools/gsrig)
        .import popa, popax
        .import snd_waves, fx_a_lo, fx_a_hi, fx_b_lo, fx_b_hi, ui_lo, ui_hi, NUI : absolute, NAUDF : absolute
        .import in_wave, in_vol, in_dvol, in_dlo, in_dhi, freq_lo, freq_hi, audf_lo, audf_hi

CTL     := $C03C
DATA    := $C03D
ADRL    := $C03E
ADRH    := $C03F
SYSVOL  := $E100CA              ; the control panel's volume

PAIRS   = 3                     ; the effects': voices 0-5
V_UI    = 6
V_WHIS  = 7
V_BLIP  = 8
V_TUNE  = 9                     ; and 10
VOICES  = 11
W_SINE  = 0                     ; waves
W_CHIP  = 4
WHISVOL = 70
BLIPVOL = 80
SND_BOOM = 1                    ; (proto.h; its bigger sizes are effects 16-18)
UI_TICK = $40
NOISE   = 5                     ; its number among the waves,
NPAGE   = 8                     ; and page in the chip's memory
RET     = 125                   ; a step's length: these are not
CALL    = 126
JUMP    = 127

        .zeropage
sptr:   .res 2                  ; a step

        .bss
s_lo:   .res VOICES             ; a voice's next step (s_hi 0: silent)
s_hi:   .res VOICES
r_lo:   .res VOICES             ; where its pattern was called from
r_hi:   .res VOICES
s_left: .res VOICES             ; sixtieths left of this one
v_vol:  .res VOICES
v_dvol: .res VOICES
v_flo:  .res VOICES
v_fhi:  .res VOICES
v_dlo:  .res VOICES
v_dhi:  .res VOICES
voice:  .res 1
keeps:  .res 1                  ; the wave isn't begun again
wavenum: .res 1
random: .res 2
on_:    .res 2                  ; the whistle, the talk: sounding
pair:   .res 1                  ; the effects' next two voices
size:   .res 1

        .data
level:  .byte   $0F

        .segment "LOWCODE"
        .a8
        .i8

; the chip's register X takes A
put:    bit     CTL
        bmi     put
        stx     ADRL
        sta     DATA
        rts

; void snd_init(void): the waves into its memory, every oscillator halted
.proc   _snd_init
        lda     f:SYSVOL
        and     #$0F
        sta     level
        jsr     regs
        ldx     #$A0            ; all 32 halted
        lda     #1
:       jsr     put
        inx
        cpx     #$C0
        bne     :-
        ldx     #$E1            ; all 32 enabled: 26320 samples a second
        lda     #$3E
        jsr     put
:       bit     CTL
        bmi     :-
        lda     level
        ora     #$60            ; its memory, moving on
        sta     CTL
        lda     #0
        sta     ADRL
        sta     ADRH
        lda     #<snd_waves
        sta     sptr
        lda     #>snd_waves
        sta     sptr+1
        ldx     #NOISE
        ldy     #0
@wave:  lda     (sptr),y
        jsr     store
        iny
        bne     @wave
        inc     sptr+1
        dex
        bne     @wave
        bit     CTL
        bmi     *-3
        lda     #NPAGE
        sta     ADRH
        lda     #0
        sta     ADRL
        lda     #$E1            ; the noise: a 16-bit shift register's bytes
        sta     random
        sta     random+1
        ldx     #8
        ldy     #0
@noise: lda     random+1
        lsr
        ror     random
        bcc     :+
        eor     #$B4
:       sta     random+1
        eor     random
        bne     :+
        lda     #1              ; (a 0 would stop it)
:       jsr     store
        iny
        bne     @noise
        dex
        bne     @noise
        jsr     regs
        jmp     _snd_stop
store:  bit     CTL
        bmi     store
        sta     DATA
        rts
regs:   bit     CTL
        bmi     regs
        lda     level           ; its registers, one at a time
        sta     CTL
        lda     #0
        sta     ADRH
        rts
.endproc

; void snd_stop(void): silence
.proc   _snd_stop
        lda     #0
        sta     pair
        sta     on_
        sta     on_+1
        ldy     #VOICES-1
:       jsr     hush
        dey
        bpl     :-
        rts
.endproc
; voice Y silent
hush:   lda     #0
        sta     s_hi,y
        tya
        ora     #$40
        tax
        lda     #0
        jsr     put
        tya
        ora     #$A0
        tax
        lda     #1
        jmp     put

; void snd_cue(uint8_t id, uint8_t size)
.proc   _snd_cue
        sta     size
        jsr     popa
        cmp     #UI_TICK
        bcs     ui
        cmp     #16
        bcs     out
        tax
        cmp     #SND_BOOM
        bne     go
        lda     size
        beq     go
        cmp     #4
        bcc     :+
        lda     #3
:       clc
        adc     #15
        tax
go:     ldy     pair
        lda     #0              ; (the tick leaves a voice without a track alone)
        sta     s_left,y
        sta     s_left+1,y
        lda     fx_a_lo,x
        sta     s_lo,y
        lda     fx_b_lo,x
        sta     s_lo+1,y
        lda     fx_a_hi,x
        sta     s_hi,y
        lda     fx_b_hi,x
        sta     s_hi+1,y
        iny
        iny
        cpy     #PAIRS*2
        bcc     :+
        ldy     #0
:       sty     pair
out:    rts
ui:     sbc     #UI_TICK
        cmp     #<NUI
        bcs     out
        tax
        lda     #0
        sta     s_left+V_UI
        lda     ui_lo,x
        sta     s_lo+V_UI
        lda     ui_hi,x
        sta     s_hi+V_UI
        rts
.endproc

; void snd_full(uint8_t on): (the Atari's: every voice is always here)
_snd_full:
        rts

; uint8_t snd_busy(void): an effect sounds still
.proc   _snd_busy
        ldx     #0
        lda     #0
        ldy     #PAIRS*2-1
:       ora     s_hi,y
        dey
        bpl     :-
        rts
.endproc

; void snd_whistle(uint8_t on, uint8_t pitch): a shell coming down; the
; pitch the Atari's divider
.proc   _snd_whistle
        tax
        jsr     popa
        ldy     #V_WHIS
        cmp     #0
        beq     still
        lda     #W_SINE
        sta     wavenum
        lda     #WHISVOL
        ; (on into held)
.endproc
; voice Y held at volume A, divider X's pitch, wave wavenum
held:   sta     v_vol,y
        cpx     #<NAUDF
        bcc     :+
        ldx     #<NAUDF - 1
:       lda     audf_lo,x
        sta     v_flo,y
        lda     audf_hi,x
        sta     v_fhi,y
        lda     on_-V_WHIS,y
        bne     @move           ; (sounding: its pitch alone)
        lda     #1
        sta     on_-V_WHIS,y
        jmp     fresh
@move:  jmp     tone
still:  lda     #0
        sta     on_-V_WHIS,y
        jmp     hush

; void snd_blip(uint8_t pitch): a tank's talk, a letter; 0 ends it
.proc   _snd_blip
        ldy     #V_BLIP
        tax
        beq     still
        lda     #W_CHIP
        sta     wavenum
        lda     #BLIPVOL
        jmp     held
.endproc

; void snd_tune(const uint8_t *ch1, const uint8_t *ch2)
.proc   _snd_tune
        pha
        phx
        ldy     #V_TUNE
        jsr     hush
        iny
        jsr     hush
        stz     s_left+V_TUNE
        stz     s_left+V_TUNE+1
        plx
        pla
        sta     s_lo+V_TUNE+1
        stx     s_hi+V_TUNE+1
        jsr     popax
        sta     s_lo+V_TUNE
        stx     s_hi+V_TUNE
        rts
.endproc

; void snd_tick(void): a sixtieth has passed
.proc   _snd_tick
        ldy     #VOICES-1
@voice: lda     s_hi,y
        beq     @next
        tyx
        lda     s_left,x
        beq     @load
        dec     s_left,x
        beq     @load
        lda     v_dvol,x        ; the volume on, from 0 to 255
        beq     @tone
        bmi     @down
        clc
        adc     v_vol,x
        bcc     @vol
        lda     #$FF
        bra     @vol
@down:  clc
        adc     v_vol,x
        bcs     @vol
        lda     #0
@vol:   sta     v_vol,x
        jsr     loud
        tyx
@tone:  lda     v_dlo,x
        ora     v_dhi,x
        beq     @next
        lda     v_flo,x
        clc
        adc     v_dlo,x
        sta     v_flo,x
        lda     v_fhi,x
        adc     v_dhi,x
        sta     v_fhi,x
        jsr     tone
@next:  dey
        bpl     @voice
        rts
@load:  jsr     load
        bra     @next
.endproc

; voice Y's pitch to the chip, and its volume
tone:   tya
        tax
        lda     v_flo,y
        jsr     put
        txa
        ora     #$20
        tax
        lda     v_fhi,y
        jmp     put
loud:   tya
        ora     #$40
        tax
        lda     v_vol,y
        jmp     put

; voice Y's next step begins
load:   sty     voice
        tyx
        lda     s_lo,x
        sta     sptr
        lda     s_hi,x
        sta     sptr+1
@next:  lda     (sptr)
        beq     @end
        and     #$7F
        cmp     #RET
        bcs     @go
        sta     s_left,x
        lda     (sptr)
        and     #$80
        sta     keeps
        ldy     #2
        lda     (sptr),y
        tay
        lda     freq_lo,y
        sta     v_flo,x
        lda     freq_hi,y
        sta     v_fhi,x
        ldy     #1
        lda     (sptr),y
        tay
        lda     in_wave,y
        sta     wavenum
        lda     in_vol,y
        sta     v_vol,x
        lda     in_dvol,y
        sta     v_dvol,x
        lda     in_dlo,y
        sta     v_dlo,x
        lda     in_dhi,y
        sta     v_dhi,x
        lda     sptr
        clc
        adc     #3
        sta     s_lo,x
        lda     sptr+1
        adc     #0
        sta     s_hi,x
        ldy     voice
        lda     keeps
        beq     fresh
        jsr     loud
        jmp     tone
@end:   ldy     voice
        jmp     hush
@go:    beq     @ret            ; a pattern's end: on where it was called
        cmp     #JUMP
        beq     @jump
        lda     sptr            ; a pattern: after it, past this
        clc
        adc     #3
        sta     r_lo,x
        lda     sptr+1
        adc     #0
        sta     r_hi,x
@jump:  ldy     #1
        lda     (sptr),y
        pha
        iny
        lda     (sptr),y
        sta     sptr+1
        pla
        sta     sptr
        jmp     @next
@ret:   lda     r_lo,x
        sta     sptr
        lda     r_hi,x
        sta     sptr+1
        jmp     @next

; the wave from its start: halted while it changes
fresh:  tya
        ora     #$A0
        tax
        lda     #1
        jsr     put
        jsr     loud
        jsr     tone
        lda     wavenum
        cmp     #NOISE
        php
        bne     :+
        lda     #NPAGE
:       pha
        tya
        ora     #$80
        tax
        pla
        jsr     put             ; the wave's page: its number, or the noise's
        tya
        ora     #$C0
        tax
        lda     #0              ; 256 bytes
        plp
        bne     :+
        lda     #$1B            ; the noise's 2K, a byte at the same pace
:       jsr     put
        tya
        ora     #$A0
        tax
        lda     #0              ; running
        jmp     put
