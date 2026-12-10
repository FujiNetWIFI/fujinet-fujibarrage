; vbwait.inc -- the vblank hops' waits on the cartridge (the shop's, the
; settings' and the keyboard's rows on the 36-column kernel), bounded by the
; timer with VBRES ticks left for the trip home: a wait run to the timer's
; end lands the screens bank's set-up late, a line long frame (Stella's
; cartridge answers from a worker thread, late under load). The screens
; bank's own waits (screens.asm TLEFT, KMIN) are the same rule.
VBRES   EQU     3

; VTLEFT -- A = the timer's ticks left; 0 once it has run out. The latch is
; tested first: INTIM read after the underflow clears it.
VTLEFT: bit     TIMINT
        bmi     VT0
        lda     INTIM
        cmp     #$F0            ; underflowed between the BIT and the read:
        bcc     VT9             ;   put the latch back
        lda     #1
        sta     TIM64T
VT0:    lda     #0
VT9:    rts

; VENDR -- end the row being composed in ink A (0: as it was set up), then
; wait for the cartridge to take it (FNBTXG's bit 7 flips: it has one row
; buffer). Carry clear: taken; set: out of time.
VENDR:  ldx     FNBTXG
        stx     MTMP
        sta     FNRSEL+FH_TEND
VE1:    lda     FNBTXG
        eor     MTMP
        bmi     VE8
        jsr     VTLEFT
        cmp     #VBRES
        bcs     VE1
        sec                     ; not in time
        rts
VE8:    clc
        rts

; TBLIT -- FBLIT's blit, its wait bounded the same way. Carry set: out of
; time (it may still land).
TBLIT:  sta     FNRSEL+FH_BSL
        stx     FNRSEL+FH_BSH
        lda     CBD
        sta     FNRSEL+FH_BDL
        lda     CBD+1
        sta     FNRSEL+FH_BDH
        lda     CBC
        sta     FNRSEL+FH_BCNT
        lda     FNBGEN
        sta     MTMP
        sty     FNRSEL+FH_BGO
TBL1:   lda     FNBGEN
        cmp     MTMP
        bne     TBL8
        jsr     VTLEFT
        cmp     #VBRES
        bcs     TBL1
        sec
        rts
TBL8:   clc
        rts
