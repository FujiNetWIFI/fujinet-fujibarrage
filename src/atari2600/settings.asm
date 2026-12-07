; settings.asm -- bank 11: the room's settings (SN_SET, SELECT from the
; waiting room): six at a time, a label row and a value row each; up/down
; pick, left/right change it (the host: ACT_SET), SELECT back, the button
; starts the game (the host). Two hops a frame, as the shop's: the overscan's
; (input; this bank keeps INPREV) and the vblank's (rows, as time allows).
; The values are the decoder's, in the screen's hidden rows 15-16 (setting k:
; plane k/12, byte SHCNT + k%12).
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"
        INCLUDE "snddefs.inc"

SHOWN   EQU     6               ; settings on the screen
PARTT   EQU     30              ; ticks a setting's two rows take (and home)
DIG     EQU     POOL+0          ; 7: a number's digits
WI      EQU     POOL+8
DN      EQU     POOL+9          ; 3: a number
DW      EQU     POOL+12
NXN     EQU     POOL+13
RP      EQU     POOL+14         ; 2: the setting's record
SK      EQU     POOL+16         ; the setting
SV      EQU     POOL+17         ; its value
SD      EQU     POOL+20         ; a number's decimals
; AIMH (on this screen): the next setting slot to draw (SHOWN: none)

        ORG     $1000
SENTRY: lda     MENT
        cmp     #ENVB
        bne     SE0
        jsr     SNEW            ; the vblank's: rows, then back (MRET)
        lda     #PARTT          ; (the link's transaction done first)
        jsr     TXWAIT
        bcs     SE00
        jsr     SDRAW
SE00:
        lda     MRET
        and     #$0F
        sta     MENT
        lda     MRET
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        jmp     MGOTO
SE0:    jsr     SNEW            ; the overscan's: the input, then on
        jsr     SIN
        lda     INCUR
        sta     INPREV
        lda     #ENWORK
        sta     MENT
        INCLUDE "next.inc"

; SNEW -- a new screen (MSHOW $FF): the first settings, all due
SNEW:   lda     MSHOW
        cmp     #$FF
        bne     SW9
        lda     #0
        sta     MSEL
        sta     MSHOW
        sta     AIMH
SW9:    rts

PRESS:  sta     MTMP
        lda     INPREV
        and     MTMP
        bne     PR0
        lda     INCUR
        and     MTMP
        rts
PR0:    lda     #0
        rts

; ---------------------------------------------------------------- input
SIN:    lda     RFLAGS          ; a state: every row again
        and     #RF_STATE
        beq     SI1
        lda     #0
        sta     AIMH
SI1:    lda     RFLAGS
        and     #(~(RF_STATE|RF_TIMER|RF_SEATS|RF_PHASE))&$FF
        sta     RFLAGS
        lda     #IN_SELECT      ; SELECT: the seats again
        jsr     PRESS
        beq     SI2
        lda     #SN_WAIT
        sta     MSCR
        lda     #(BKSCR<<4)|ENENTER
        sta     MRET
        lda     LFLAGS
        ora     #LF_RESYNC
        sta     LFLAGS
        rts
SI2:    lda     #IN_UP
        jsr     PRESS
        beq     SI3
        lda     MSEL
        bne     SI2A
SI2R:   rts
SI2A:   dec     MSEL
        lda     MSEL
        cmp     MSHOW
        bcs     SI2R
        sta     MSHOW           ; (the list moves: all of it)
        lda     #0
        sta     AIMH
        rts
SI3:    lda     #IN_DOWN
        jsr     PRESS
        beq     SI4
        ldx     MSEL
        inx
        cpx     #NSETS
        bcs     SI9
        stx     MSEL
        txa
        sec
        sbc     MSHOW
        cmp     #SHOWN
        bcc     SI9
        inc     MSHOW
        lda     #0
        sta     AIMH
        rts
SI4:    ldx     MYSEAT          ; the host's alone
        cpx     HOST
        bne     SI9
        lda     LACT
        bne     SI9
        lda     #IN_FIRE        ; the button: start
        jsr     PRESS
        beq     SI5
        lda     #ACT_START
        sta     LACT
        lda     #SFX_UI_GO
        sta     SNDE
        rts
SI5:    ldx     #$FF            ; left/right: the value before / after
        lda     #IN_LEFT
        jsr     PRESS
        bne     SI6
        ldx     #1
        lda     #IN_RIGHT
        jsr     PRESS
        beq     SI9
SI6:    stx     WI
        lda     MSEL
        jsr     SREC            ; RP, SK, SV; A = its count
        sta     DW
        lda     SV
        clc
        adc     WI
        bmi     SI7             ; (under 0: the last)
        cmp     DW
        bcc     SI8
        lda     #0              ; (past the last: the first)
        beq     SI8
SI7:    ldx     DW
        dex
        txa
SI8:    sta     LARG2
        lda     SK
        sta     LARG
        lda     #ACT_SET
        sta     LACT
        lda     #SFX_UI_SELECT
        sta     SNDE
SI9:    rts

; SREC -- setting A: SK = it, SV = its value, RP = its record past the
; label (at its type); A = its count, Y = 1 (the count's offset)
SREC:   sta     SK
        tax
        lda     SRECL,x
        sta     RP
        lda     SRECH,x
        sta     RP+1
        ldy     #0              ; past the label
SR1:    lda     (RP),y
        beq     SR2
        iny
        bne     SR1
SR2:    iny
        tya
        clc
        adc     RP
        sta     RP
        bcc     SR3
        inc     RP+1
SR3:    lda     SK              ; its value: plane k/12, byte SHCNT + k%12
        ldx     #0
SR4:    cmp     #12
        bcc     SR5
        sbc     #12
        inx
        bne     SR4
SR5:    adc     #SHCNT
        tay
        lda     SHPLO,x
        sta     DN
        lda     SHPHI,x
        sta     DN+1
        lda     (DN),y
        sta     SV
        ldy     #1
        lda     (RP),y
        rts

; ---------------------------------------------------------------- rows
; SDRAW -- the due settings' rows while the time lasts
SDRAW:  bit     TIMINT
        bmi     SD9
        lda     INTIM
        cmp     #PARTT
        bcc     SD9
        lda     AIMH
        cmp     #SHOWN
        bcs     SD9
        inc     AIMH
        jsr     SSLOT
        jmp     SDRAW
SD9:    rts
; SSLOT -- slot A (0-5): rows 2+2A (the label) and 3+2A (the value)
SSLOT:  sta     WI
        asl     a
        clc
        adc     #2
        sta     NXN             ; (the label's row)
        jsr     FNROWA
        lda     WI
        clc
        adc     MSHOW
        cmp     #NSETS
        bcs     SS8             ; (past the last: blank rows)
        tax
        lda     SRECL,x
        sta     RP
        lda     SRECH,x
        sta     RP+1
        ldy     #0
SS1:    lda     (RP),y
        beq     SS2
        jsr     FNCHR
        iny
        bne     SS1
SS2:    lda     #0
        sta     FNRSEL+FH_TEND
        inc     NXN
        lda     NXN
        jsr     FNROWA
        lda     WI
        clc
        adc     MSHOW
        jsr     SREC            ; A = the count, Y = 1
        ldy     #0
        lda     (RP),y          ; the type
        bne     SNUM
        ldy     #2              ; a choice: past SV names
        ldx     SV
SC1:    dex
        bmi     SC3
SC2:    lda     (RP),y
        iny
        cmp     #0
        bne     SC2
        beq     SC1
SC3:    lda     (RP),y
        beq     SS9
        jsr     FNCHR
        iny
        bne     SC3
SS8:    lda     #0
        sta     FNRSEL+FH_TEND
        inc     NXN
        lda     NXN
        jsr     FNROWA
SS9:    lda     #0
        sta     FNRSEL+FH_TEND
        rts
; SNUM -- a number: min + value x step, with its decimals
SNUM:   ldy     #2
        lda     (RP),y
        sta     DN
        iny
        lda     (RP),y
        sta     DN+1
        lda     #0
        sta     DN+2
        iny
        lda     (RP),y
        sta     DW              ; (the step: DW low, SD high)
        iny
        lda     (RP),y
        sta     SD
        iny
        lda     (RP),y
        pha                     ; the decimals
        ldx     SV
SN1:    dex
        bmi     SN2
        lda     DN
        clc
        adc     DW
        sta     DN
        lda     DN+1
        adc     SD
        sta     DN+1
        bcc     SN1
        inc     DN+2
        bne     SN1
SN2:    pla
        sta     SD              ; (now the decimals)
; the digits, 7 of them, then printed: no leading zeros before the point
        ldx     #0
DG1:    lda     #'0'
        sta     DIG,x
DG2:    lda     DN              ; DN - 10^(6-y), kept if not under 0
        sec
        sbc     PWRL,x
        sta     MTMP2
        lda     DN+1
        sbc     PWRH,x
        sta     MTMP
        lda     DN+2
        sbc     PWRU,x
        bcc     DG3
        sta     DN+2
        lda     MTMP
        sta     DN+1
        lda     MTMP2
        sta     DN
        inc     DIG,x
        bne     DG2
DG3:    inx
        cpx     #6
        bcc     DG1
        lda     DN
        ora     #'0'
        sta     DIG+6
        ldy     #0              ; the first digit shown: the first not 0,
DG4:    cpy     #6              ;   or the units' place less the decimals
        bcs     DG5
        tya
        clc
        adc     SD
        cmp     #6
        bcs     DG5
        lda     DIG,y
        cmp     #'0'
        bne     DG5
        iny
        bne     DG4
DG5:    lda     #7              ; (where the point goes: 7 - decimals)
        sec
        sbc     SD
        sta     WI
DG6:    cpy     WI
        bne     DG7
        lda     SD
        beq     DG7
        lda     #'.'
        jsr     FNCHR
DG7:    lda     DIG,y
        jsr     FNCHR
        iny
        cpy     #7
        bcc     DG6
        jmp     SS9

        INCLUDE "blit.inc"

DSTART:
        INCLUDE "catset.inc"
; powers of ten, 1000000 ... 10 (24-bit)
PWRL:   DB      1000000&$FF,100000&$FF,10000&$FF,1000&$FF,100&$FF,10
PWRH:   DB      (1000000>>8)&$FF,(100000>>8)&$FF,(10000>>8)&$FF,(1000>>8)&$FF,0,0
PWRU:   DB      1000000>>16,100000>>16,0,0,0,0
; the hidden rows' planes 0-3
SHPLO:  DB      (FNTEXT+0*$80)&$FF,(FNTEXT+1*$80)&$FF,(FNTEXT+2*$80)&$FF,(FNTEXT+3*$80)&$FF
SHPHI:  DB      (FNTEXT+0*$80)>>8,(FNTEXT+1*$80)>>8,(FNTEXT+2*$80)>>8,(FNTEXT+3*$80)>>8
        END
