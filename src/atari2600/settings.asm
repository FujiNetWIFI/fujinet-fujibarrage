; settings.asm -- bank 11: the room's settings (SN_SET, SELECT from the
; waiting room), on the 36-column kernel: SETN at a time, a row each (the
; label, then the value at column SETVC; the cursor's row has the
; cartridge's bar, a '>' in column 0); up/down pick, left/right change it
; (the host: ACT_SET), SELECT back, the button starts the game (the host).
; Two hops a frame, as the shop's: the overscan's (input; this bank keeps
; INPREV) and the vblank's (rows, as time allows). The values are the
; decoder's, in the planes (setting k: plane k/12, byte SHCNT + k%12).
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"
        INCLUDE "snddefs.inc"
        INCLUDE "scrpos.inc"

SHOWN   EQU     SETN            ; settings on the screen
PARTT   EQU     23              ; ticks a setting's row takes (21.7 measured) and home
DIG     EQU     POOL+0          ; 7: a number's digits
WI      EQU     POOL+8
DN      EQU     POOL+9          ; 2: the value's plane (SREC)
TB      EQU     POOL+9          ; 4: a number's step, doubled (BCD)
DW      EQU     POOL+13
RP      EQU     POOL+14         ; 2: the setting's record
SK      EQU     POOL+16         ; the setting
SV      EQU     POOL+17         ; its value
SD      EQU     POOL+20         ; a number's decimals
AC      EQU     POOL+21         ; 4: the number (BCD)
; AIMH (on this screen): the next setting slot to draw (SHOWN: none); bit 7
; ST_BAR: the bar's column (the cursor moved in the window)
ST_BAR  EQU     $80
BART    EQU     9               ; ticks the bar may take (3 blits)
; the bar's row as drawn (plane 4, zeroed with the values by SETUP, as the
; first paint draws it on row 0): a move redraws two cells
BARDRB  EQU     4*$80+100
BARDR   EQU     FNTEXT+BARDRB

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
SI2A:   cmp     MSHOW
        beq     SIUS
        dec     MSEL            ; in the window: the bar moves (the vblank's:
STBARN: lda     #ST_BAR         ;   AIMH's bit 7)
        ora     AIMH
        sta     AIMH
        rts
SIUS:   dec     MSEL            ; at its top: the list moves (all of it,
        dec     MSHOW           ;   which draws the bar)
SIALL:  lda     #0
        sta     AIMH
        rts
SI3:    lda     #IN_DOWN
        jsr     PRESS
        beq     SI4
        ldx     MSEL
        inx
        cpx     #NSETS
        bcs     SI9
        txa
        sec
        sbc     MSHOW
        cmp     #SHOWN
        bcs     SIDS
        inc     MSEL            ; in the window: the bar moves
        bne     STBARN
SIDS:   inc     MSEL            ; past its bottom: the list moves
        inc     MSHOW
        jmp     SIALL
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

; STBARS -- the bar to the cursor's row (MSEL - MSHOW): column 0's '>' off
; the row it is on (BARDR) and on the cursor's, then BARDR. Carry set: out
; of time (ST_BAR stays: the next frame does it again, the same way).
STBARS: lda     MSEL
        sec
        sbc     MSHOW
        sta     SK              ; (the cursor's row)
        cmp     BARDR
        beq     STB8
        lda     BARDR
        ldx     #' '
        jsr     STCELL
        bcs     STB9
        lda     SK
        ldx     #'>'
        jsr     STCELL
        bcs     STB9
        lda     #BARDRB&$FF
        sta     CBD
        lda     #BARDRB>>8
        sta     CBD+1
        lda     SK
        ldx     #0
        ldy     #FB_POKE
        jmp     TBLIT
STB8:   clc
STB9:   rts
; STCELL -- row A's column 0 = X
STCELL: tay
        lda     STBL,y
        sta     CBD
        lda     #0
        cpy     #6              ; (rows 8 up: 288 up)
        rol     a
        sta     CBD+1
        txa
        ldx     #0
        ldy     #FB_TCELL
        jmp     TBLIT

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
SDRAW:  bit     AIMH            ; the bar first (a move)
        bpl     SD0
        jsr     VTLEFT
        cmp     #BART
        bcc     SD9
        jsr     STBARS
        bcs     SD9
        lda     AIMH
        and     #(~ST_BAR)&$FF
        sta     AIMH
SD0:    jsr     VTLEFT
        cmp     #PARTT
        bcc     SD9
        lda     AIMH
        and     #$7F
        cmp     #SHOWN
        bcs     SD9
        inc     AIMH
        jsr     SSLOT
        jmp     SDRAW
SD9:    rts
; SSLOT -- slot A (0 to SHOWN-1): row SETR0 + A, the bar if it is the
; cursor's, the label, the value at column SETVC (past the last: blank)
SSLOT:  sta     WI
        clc
        adc     #SETR0
        jsr     FNROWA
        lda     WI
        clc
        adc     MSHOW
        cmp     #NSETS
        bcs     SS9
        ldx     #' '            ; the bar's column
        cmp     MSEL
        bne     SS0
        ldx     #'>'
SS0:    stx     FNRSEL+FH_TCHR
        ldx     #' '
        stx     FNRSEL+FH_TCHR
        tax
        lda     SRECL,x         ; the label
        sta     RP
        lda     SRECH,x
        sta     RP+1
        ldy     #0
SS1:    lda     (RP),y
        beq     SS2
        sta     FNRSEL+FH_TCHR
        iny
        bne     SS1
SS2:    sty     DW              ; padded to the value's column
        lda     #SETVC-2
        sec
        sbc     DW
        jsr     FNSPC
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
        sta     FNRSEL+FH_TCHR
        iny
        bne     SC3
; SS9 -- the row composed (its ink as set up), then the cart's render
; waited for (vbwait.inc)
SS9:    lda     #0
        jmp     VENDR
; SNUM -- a number: min + value x step, in decimal mode (the record's min
; and step are BCD: shift and add, a bit of the value at a time), with its
; decimals
SNUM:   ldy     #2
        lda     (RP),y
        sta     AC
        iny
        lda     (RP),y
        sta     AC+1
        ldx     #0
        stx     AC+2
        stx     AC+3
        stx     TB+3
        iny
        lda     (RP),y
        sta     TB
        iny
        lda     (RP),y
        sta     TB+1
        iny
        lda     (RP),y
        sta     TB+2
        iny
        lda     (RP),y
        sta     SD              ; the decimals
        lda     SV
        sta     WI
        sed
SN1:    lsr     WI
        bcc     SN2
        clc
        ldx     #0
SN1A:   lda     AC,x            ; AC += TB
        adc     TB,x
        sta     AC,x
        inx
        txa                     ; (keeps the carry)
        eor     #4
        bne     SN1A
SN2:    lda     WI
        beq     SN3
        clc
        ldx     #0
SN2A:   lda     TB,x            ; TB *= 2
        adc     TB,x
        sta     TB,x
        inx
        txa
        eor     #4
        bne     SN2A
        beq     SN1
SN3:    cld
; the digits, 7 of them (AC+3's low nibble the millions), then printed: no
; leading zeros before the point
        lda     AC+3
        and     #$0F
        ora     #'0'
        sta     DIG
        ldy     #1
        ldx     #2
UN1:    lda     AC,x
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        ora     #'0'
        sta     DIG,y
        iny
        lda     AC,x
        and     #$0F
        ora     #'0'
        sta     DIG,y
        iny
        dex
        bpl     UN1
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
        sta     FNRSEL+FH_TCHR
DG7:    lda     DIG,y
        sta     FNRSEL+FH_TCHR
        iny
        cpy     #7
        bcc     DG6
        jmp     SS9

        INCLUDE "blit.inc"
        INCLUDE "vbwait.inc"

DSTART:
        INCLUDE "catset.inc"
; the rows' column 0, low (rows SETR0.. x 36)
STBL:   DB      (((SETR0+0)*36)&$FF),(((SETR0+1)*36)&$FF),(((SETR0+2)*36)&$FF),(((SETR0+3)*36)&$FF),(((SETR0+4)*36)&$FF)
        DB      (((SETR0+5)*36)&$FF),(((SETR0+6)*36)&$FF),(((SETR0+7)*36)&$FF),(((SETR0+8)*36)&$FF),(((SETR0+9)*36)&$FF)
        DB      (((SETR0+10)*36)&$FF)
        IF      ((SETR0+5)*36 > 255) || ((SETR0+6)*36 < 256)
        ERROR   "STBAR's high byte is (row index >= 6)"
        ENDIF
; the hidden rows' planes 0-3
SHPLO:  DB      (FNTEXT+0*$80)&$FF,(FNTEXT+1*$80)&$FF,(FNTEXT+2*$80)&$FF,(FNTEXT+3*$80)&$FF
SHPHI:  DB      (FNTEXT+0*$80)>>8,(FNTEXT+1*$80)>>8,(FNTEXT+2*$80)>>8,(FNTEXT+3*$80)>>8
        END
