;
; gslow.s -- the IIgs's hardware under the game: the way to the engine
; (engine.s), the clock, the switches, the paddles. (FujiBlast's;
; src/apple2/lowlevel.s's counterpart.) The C runs as it does on every Apple II, in bank 0 with the
; 65816 as a 6502.
;
; The clock: the vertical blank latches ($C046 bit 3) once its interrupt is
; enabled ($C041 bit 3), and the CPU's interrupts are masked, so none is
; ever taken: frame_tick finds the latch set and clears it. A blank that
; comes while the engine draws a screen it counts itself (vbls), so none is
; lost there. Where the blank comes 50 times a second every fifth one
; counts two jiffies.
;
        .setcpu "65816"
        .include "gs.inc"

        .export _gs_call, _gs_on, _gs_off, _gs_setup, _gs_shadow
        .export _clk_init, _frame_tick, _vbl_pal, _joy_read
        .export _frame_count, _clk_pal
        .export _gs_booted
        .export vbls
        .exportzp _joy_x, _joy_y, _btn_latch
        .import _snd_tick
        .importzp tmp1, tmp2

ENGINE  = $01A000

        .zeropage
_joy_x:     .res 1
_joy_y:     .res 1
_btn_latch: .res 1              ; a button went down since input.c last looked ($80)

        .data                   ; (not BSS: the constructor runs first)
_frame_count: .word 0
_clk_pal:     .byte 0           ; the blank is 50 a second
pal_n:        .byte 0
dtmp:         .byte 0
was35:        .byte 0           ; the machine's switches as they were
was36:        .byte 0
was34:        .byte 0
was29:        .byte 0
was41:        .byte 0
vbls:         .byte 0           ; blanks the engine counted

        .segment "LOWCODE"
        .a8
        .i8

; void __fastcall__ gs_call(uint8_t what): the engine, in native mode, its
; data bank (1) for it (the direct page is page 0 for both), and back
.proc   _gs_call
        php
        sei
        clc
        xce
        rep     #$30
        .a16
        .i16
        and     #$FF
        tax
        pea     $0101
        plb
        plb
        jsl     ENGINE
        pea     $0000
        plb
        plb
        sep     #$30
        .a8
        .i8
        sec
        xce
        plp
        rts
.endproc

; uint8_t gs_booted(void): the system the machine was started with, as
; GS/OS leaves it for ProDOS 8 (0 ProDOS 8, 1 GS/OS)
.proc   _gs_booted
        lda     f:$E100BD
        ldx     #0
        rts
.endproc

; void gs_setup(void): the fast clock, bank 1's screen copied to what shows
; (and bank 0's old hi-res pages not: they are the program's memory, and
; every write to them would wait for the slow side)
.proc   _gs_setup
        lda     $C035
        sta     was35
        and     #$F7
        ora     #$06
        sta     $C035
        lda     $C036
        sta     was36
        ora     #$80
        sta     $C036
        lda     $C034
        sta     was34
        lda     $C029
        sta     was29
        rts
.endproc

; void __fastcall__ gs_shadow(uint8_t on): what is drawn shows, or not
.proc   _gs_shadow
        eor     #1
        asl
        asl
        asl
        sta     dtmp
        lda     $C035
        and     #$F7
        ora     dtmp
        sta     $C035
        rts
.endproc

; void gs_on(void): Super Hi-Res, in colour, a black border
.proc   _gs_on
        lda     $C034
        and     #$F0            ; (the high half is the clock chip's)
        sta     $C034
        lda     $C029
        and     #$DF
        ora     #$C0
        sta     $C029
        rts
.endproc

; void gs_off(void): everything as it was, the text screen showing
.proc   _gs_off
        lda     was41
        sta     $C041
        sta     $C047
        lda     was29
        and     #$7F
        sta     $C029
        lda     $C034
        and     #$F0
        sta     dtmp
        lda     was34
        and     #$0F
        ora     dtmp
        sta     $C034
        lda     was35
        sta     $C035
        lda     was36
        sta     $C036
        sta     $C051
        sta     $C054
        rts
.endproc

; void clk_init(void)
.proc   _clk_init
        sei
        lda     $C041
        sta     was41
        and     #$F7            ; (never two of them)
        ora     #$08
        sta     $C041
        sta     $C047
        rts
.endproc

; void frame_tick(void): the blanks since the last call counted
_frame_tick:
        lda     $C046
        and     #$08
        beq     :+
        sta     $C047
        inc     vbls
:       lda     vbls
        beq     buttons
        dec     vbls
        jsr     tick            ; a jiffy, or (50 a second) every fifth one two
        lda     _clk_pal
        beq     :-
        inc     pal_n
        lda     pal_n
        cmp     #5
        bcc     :-
        lda     #0
        sta     pal_n
        jsr     tick
        jmp     :-
buttons:
        lda     $C061
        ora     $C062
        ora     _btn_latch
        sta     _btn_latch
        rts
tick:   inc     _frame_count
        bne     :+
        inc     _frame_count+1
:       jmp     _snd_tick       ; (snd.s: the sound's sixtieth)

; uint8_t vbl_pal(void): 1 when the blank comes 50 times a second: it is
; then five eighths as long as the picture's 192 lines, else near a third.
; (The passes of a loop through each are counted, so the machine's speed is
; no matter.)
.proc   _vbl_pal
w1:     bit     $C019           ; (bit 7 set in the blank)
        bpl     w1
w2:     bit     $C019
        bmi     w2
w3:     bit     $C019           ; the next blank's start
        bpl     w3
        jsr     zero
p1:     jsr     one             ; through it
        bit     $C019
        bmi     p1
        lda     tmp2
        sta     dtmp
        lda     tmp1
        pha
        jsr     zero
p2:     jsr     one             ; through the picture
        bit     $C019
        bpl     p2
        pla                     ; twice the blank more than the picture?
        asl
        rol     dtmp
        cmp     tmp1
        lda     dtmp
        sbc     tmp2
        lda     #0
        ldx     #0
        rol                     ; (the carry: no borrow)
        rts
zero:   lda     #0
        sta     tmp1
        sta     tmp2
        rts
one:    inc     tmp1
        bne     :+
        inc     tmp2
:       rts
.endproc

; void joy_read(void): both paddle timers in one loop, into joy_x and joy_y
; (timers still running are waited out first), at a 6502's speed
.proc   _joy_read
        lda     $C036
        pha
        and     #$7F
        sta     $C036
        ldy     #0
:       lda     $C064
        ora     $C065
        bpl     :+
        dey
        bne     :-
:       lda     #0
        sta     _joy_x
        sta     _joy_y
        tax
        lda     $C070
loop:   lda     $C064
        bpl     :+
        inc     _joy_x
:       lda     $C065
        bpl     :+
        inc     _joy_y
:       inx
        beq     done
        lda     $C064
        ora     $C065
        bmi     loop
done:   pla
        sta     $C036
        rts
.endproc

; plat.c's plat_boot runs as a constructor: before main, in the ONCE
; segment (BSS takes the room after).
        .import         _plat_boot
        .segment "ONCE"
boot:   jmp     _plat_boot
        .constructor    boot
