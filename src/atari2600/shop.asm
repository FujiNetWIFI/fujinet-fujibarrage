; shop.asm -- bank 10: the shop and the results. Two hops a frame on those
; screens: the overscan's (from the play bank: the stick and the button,
; which this bank keeps INPREV for) and the vblank's (from the screens
; bank: the live rows, composed by the cart, as many as the time allows --
; a picture's worth of composing would not fit an overscan).
;
; The shop: DONE, then what the room's arms level sells (the catalog's
; items but the mini missile, by level: a prefix of CSORT). Up/down pick,
; the button buys a bundle (DONE: done), left sells one. Rows: 0 the round
; and the clock, 1 my cash, 3-10 the list, 11-12 the pick's price and my
; stock (the decoder keeps those in the screen's hidden rows 15-16).
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"
        INCLUDE "snddefs.inc"

WI      EQU     POOL+21
NXN     EQU     POOL+22
DN      EQU     POOL+24         ; 3: DECN's number
DW      EQU     POOL+27         ; DECN's weight
; AIMH (on these screens): the rows due -- SH_R0, SH_R1, SH_R11, SH_R12,
; and the low nibble the next list row (SHROWS: none)
SH_R0   EQU     $10
SH_R1   EQU     $20
SH_R11  EQU     $40
SH_R12  EQU     $80
SHROWS  EQU     8
PARTT   EQU     22              ; ticks a row may take (and the trip home)

        ORG     $1000
HENTRY: lda     MENT
        cmp     #ENVB
        bne     HE0
; ---- the vblank's: rows while the time lasts, then back (MRET)
        jsr     SHNEW
        lda     #PARTT          ; (the link's transaction done first)
        jsr     TXWAIT
        bcs     HV9
        lda     MSCR
        cmp     #SN_SHOP
        bne     HV1
        jsr     SHDRAW
        jmp     HV9
HV1:    jsr     RESULTS
HV9:    lda     MRET
        and     #$0F
        sta     MENT
        lda     MRET
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        jmp     MGOTO
; ---- the overscan's: the input, then on
HE0:    jsr     SHNEW
        lda     MSCR
        cmp     #SN_SHOP
        bne     HE8
        jsr     SHIN
HE8:    lda     INCUR           ; (the input was ours)
        sta     INPREV
        lda     #ENWORK
        sta     MENT
        INCLUDE "next.inc"

; SHNEW -- a new screen (MSHOW $FF: the screens bank's SETUP): the cursor
; at the top, every row due
SHNEW:  lda     MSHOW
        cmp     #$FF
        bne     SN9
        lda     #0
        sta     MSEL
        sta     MSHOW
        lda     #SH_R0|SH_R1|SH_R11|SH_R12
        sta     AIMH
        lda     RFLAGS          ; (the results: drawn once the state says)
        ora     #RF_STATE
        sta     RFLAGS
SN9:    rts

; PRESS -- Z clear if button A (IN_*) went down this frame.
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
SHIN:   lda     RFLAGS          ; a state: every row; the clock: row 0
        and     #RF_STATE
        beq     SI1
        lda     #SH_R0|SH_R1|SH_R11|SH_R12
        sta     AIMH
SI1:    lda     RFLAGS
        and     #RF_TIMER
        beq     SI2
        lda     AIMH
        ora     #SH_R0
        sta     AIMH
SI2:    lda     RFLAGS
        and     #(~(RF_STATE|RF_TIMER|RF_SEATS|RF_PHASE))&$FF
        sta     RFLAGS
        lda     MYFL            ; done: nothing more to choose
        and     #PF_DONE
        bne     SI0R
        lda     #IN_UP
        jsr     PRESS
        beq     SI4
        lda     MSEL
        bne     SI0A
SI0R:   rts
SI0A:   dec     MSEL
        lda     MSEL
        cmp     MSHOW
        bcs     SI3
        sta     MSHOW           ; (the list moves: all its rows)
        lda     AIMH
        and     #$F0
        sta     AIMH
SI3:    lda     AIMH            ; (the pick's rows)
        ora     #SH_R11|SH_R12
        sta     AIMH
        lda     #SFX_UI_TICK
        ldx     SNDE
        bne     SI3A
        sta     SNDE
SI3A:   rts
SI4:    lda     #IN_DOWN
        jsr     PRESS
        beq     SI5
        jsr     SHLEN
        ldx     MSEL
        inx
        cpx     WI
        bcs     SI9
        stx     MSEL
        txa
        sec
        sbc     MSHOW
        cmp     #SHROWS
        bcc     SI3
        inc     MSHOW
        lda     AIMH
        and     #$F0
        sta     AIMH
        jmp     SI3
SI5:    lda     LACT            ; one action at a time
        bne     SI9
        lda     #IN_FIRE
        jsr     PRESS
        beq     SI6
        lda     MSEL
        bne     SI5A
        lda     #ACT_DONE       ; DONE
        sta     LACT
        lda     #SFX_UI_GO
        sta     SNDE
        rts
SI5A:   jsr     SHAT            ; buy a bundle
        lda     #ACT_BUY
        bne     SI7
SI6:    lda     #IN_LEFT
        jsr     PRESS
        beq     SI9
        lda     MSEL
        beq     SI9
        jsr     SHAT            ; sell one
        lda     #ACT_SELL
SI7:    cpx     #$FF
        beq     SI9
        stx     LARG
        ldx     #1
        stx     LARG2
        sta     LACT
        lda     #SFX_UI_SELECT
        sta     SNDE
SI9:    rts
; SHLEN -- WI = the list's length (DONE and what is on sale)
SHLEN:  ldx     ARMS
        cpx     #5
        bcc     SL1
        ldx     #4
SL1:    lda     CSN,x
        sta     WI
        inc     WI
        rts
; SHAT -- X = list entry MSEL's item (or A's: SHATA), $FF past the end
SHAT:   lda     MSEL
SHATA:  cmp     #0              ; (DONE: no item)
        beq     SA9
        pha
        jsr     SHLEN
        pla
        cmp     WI
        bcs     SA9
        tax
        lda     CSORT-1,x
        tax
        rts
SA9:    ldx     #$FF
        rts

; ---------------------------------------------------------------- rows
; SHDRAW -- the rows due, while a row's time is left
SHDRAW: bit     TIMINT
        bmi     SD9
        lda     INTIM
        cmp     #PARTT
        bcc     SD9
        lda     AIMH
        and     #SH_R0
        beq     SD1
        eor     AIMH
        sta     AIMH
        jsr     SHR0
        jmp     SHDRAW
SD1:    lda     AIMH
        and     #SH_R1
        beq     SD2
        eor     AIMH
        sta     AIMH
        jsr     SHR1
        jmp     SHDRAW
SD2:    lda     AIMH
        and     #SH_R11
        beq     SD3
        eor     AIMH
        sta     AIMH
        jsr     SHR11
        jmp     SHDRAW
SD3:    lda     AIMH
        and     #SH_R12
        beq     SD4
        eor     AIMH
        sta     AIMH
        jsr     SHR12
        jmp     SHDRAW
SD4:    lda     AIMH
        and     #$0F
        cmp     #SHROWS
        bcs     SD9
        inc     AIMH
        jsr     SHROW
        jmp     SHDRAW
SD9:    rts
; SHR0 -- SHOP Rnn and the clock
SHR0:   lda     #0
        jsr     FNROWA
        ldx     #SHTXT-HTXT
        jsr     HSTR
        ldx     SHRND
        inx
        txa
        jsr     DEC2
        lda     #3
        jsr     FNSPC
        lda     TIMER
        jsr     DEC2
        jmp     ROWEND
; SHR1 -- CASH nnnnnnn
SHR1:   lda     #1
        jsr     FNROWA
        ldx     #CASHTXT-HTXT
        jsr     HSTR
        lda     SHCASH
        sta     DN
        lda     SHCASH+1
        sta     DN+1
        lda     SHCASH+2
        sta     DN+2
        lda     SHCASH+3        ; (16 million and more: 9999999)
        bne     R1X
        ldx     #0              ; from millions: seven digits
        jsr     DECN
        jmp     ROWEND
R1X:    ldx     #7
        lda     #'9'
R1Y:    jsr     FNCHR
        dex
        bne     R1Y
        jmp     ROWEND
RE1:    jmp     ROWEND
; SHR11 -- the pick's $price X bundle; done: DONE: WAIT
SHR11:  lda     #11
        jsr     FNROWA
        lda     MYFL
        and     #PF_DONE
        beq     R11A
        ldx     #WAITTXT-HTXT
        jsr     HSTR
        jmp     ROWEND
R11A:   jsr     SHAT
        cpx     #$FF
        beq     RE1
        stx     WI
        lda     #'$'
        jsr     FNCHR
        ldx     WI
        lda     CPRL,x
        sta     DN
        lda     CPRH,x
        sta     DN+1
        lda     #0
        sta     DN+2
        ldx     #2*4            ; from ten thousands: five digits
        jsr     DECN
        ldx     #XTXT-HTXT
        jsr     HSTR
        ldx     WI
        lda     CBUN,x
        jsr     DEC2
        jmp     ROWEND
; SHR12 -- OWN n: my stock of the pick (plane k/12, byte SHCNT + k%12)
SHR12:  lda     #12
        jsr     FNROWA
        jsr     SHAT
        cpx     #$FF
        beq     RE1
        txa
        ldy     #0
R12A:   cmp     #12
        bcc     R12B
        sbc     #12
        iny
        bne     R12A
R12B:   adc     #SHCNT
        tax
        lda     SHPLO,y
        sta     BPTR
        lda     SHPHI,y
        sta     BPTR+1
        txa
        tay
        lda     (BPTR),y
        pha
        ldx     #OWNTXT-HTXT
        jsr     HSTR
        pla
        jsr     DEC3
        jmp     ROWEND
; SHROW -- list row A-1 (AIMH's nibble was A-1): its entry's name (DONE
; first; nothing past the end)
SHROW:  lda     AIMH
        and     #$0F
        sec
        sbc     #1
        pha
        clc
        adc     #3
        jsr     FNROWA
        pla
        clc
        adc     MSHOW
        beq     SR0
        jsr     SHATA
        cpx     #$FF
        beq     ROWEND
        txa
        jsr     CNAME
        ldy     #0
SR1:    lda     (BPTR),y
        jsr     FNCHR
        iny
        cpy     #12
        bne     SR1
        beq     ROWEND
SR0:    ldx     #DONETXT-HTXT
        jsr     HSTR
ROWEND: lda     #0
        sta     FNRSEL+FH_TEND
        rts

; ---------------------------------------------------------------- results
; RESULTS -- row 1 ROUND OVER / GAME OVER, row 3 the winner's name (the
; seats' rows are the decoder's), when the state says (the vblank's hop)
RESULTS: lda    RFLAGS
        and     #RF_STATE|RF_PHASE
        beq     RS9
        bit     TIMINT
        bmi     RS9
        lda     INTIM
        cmp     #PARTT
        bcc     RS9
        lda     RFLAGS
        and     #(~(RF_STATE|RF_PHASE|RF_SEATS|RF_TIMER))&$FF
        sta     RFLAGS
        lda     #1
        jsr     FNROWA
        ldx     #ROVTXT-HTXT
        lda     PHASE
        cmp     #PH_GAMEOVER
        bne     RS2
        ldx     #GOVTXT-HTXT
RS2:    jsr     HSTR
        jsr     ROWEND
        lda     RESULT
        cmp     #10
        bcs     RS3
        jsr     NAMEWIN
        lda     #3
        jsr     FNROWA
        jsr     NAME8
        jmp     ROWEND
RS3:    lda     #3
        jsr     FNROWA
        ldx     #NOBTXT-HTXT
        jsr     HSTR
        jmp     ROWEND
RS9:    rts

; DECN -- DN (24-bit) as digits, from power X/4 of PWR (0: millions, 8:
; ten thousands), leading zeros as spaces; a digit is found by trying 8, 4,
; 2 and 1 times its power (four subtractions, whatever the digit)
DECN:   lda     #0
        sta     NXN
DN1:    lda     #8
        sta     DW
        ldy     #0
DN2:    lda     DN              ; DN - PWR[X] (24-bit), kept if not under 0
        sec
        sbc     PWRL,x
        sta     MTMP2
        lda     DN+1
        sbc     PWRH,x
        sta     MTMP
        lda     DN+2
        sbc     PWRU,x
        bcc     DN3
        sta     DN+2
        lda     MTMP
        sta     DN+1
        lda     MTMP2
        sta     DN
        tya
        ora     DW
        tay
DN3:    inx
        lsr     DW
        bne     DN2
        tya                     ; the digit
        bne     DN4
        lda     NXN
        bne     DN4A
        lda     #' '
        jsr     FNCHR
        jmp     DN5
DN4:    inc     NXN
DN4A:   tya
        clc
        adc     #'0'
        jsr     FNCHR
DN5:    cpx     #6*4
        bcc     DN1
        lda     DN              ; the units
        clc
        adc     #'0'
        jmp     FNCHR

; CNAME -- BPTR = item A's name (CNAMES + 12 A: past a byte)
CNAME:  ldx     #0
        stx     BPTR+1
        sta     BPTR
        asl     a               ; 3 A
        rol     BPTR+1
        adc     BPTR
        sta     BPTR
        lda     BPTR+1
        adc     #0
        sta     BPTR+1
        asl     BPTR            ; 12 A
        rol     BPTR+1
        asl     BPTR
        rol     BPTR+1
        lda     BPTR
        clc
        adc     #CNAMES&$FF
        sta     BPTR
        lda     BPTR+1
        adc     #CNAMES>>8
        sta     BPTR+1
        rts
; NAMEWIN -- seat A's name (PB_NAMES[A * 8], 8 bytes) into the window
NAMEWIN: asl    a
        asl     a
        asl     a
        pha
        lda     #PB_NAMES
        sta     FNRSEL+FH_PATHO
        lda     #WINB
        sta     CBD
        lda     #0
        sta     CBD+1
        lda     #8
        sta     CBC
        pla
        ldx     #0
        ldy     #FB_PPOKE
        jsr     FBLIT
        lda     #$FF            ; (the window is not the terrain's now)
        sta     TWIN
        rts
; NAME8 -- the window's 8 name bytes into the row (0: a space)
NAME8:  ldx     #0
NM1:    lda     WIN,x
        bne     NM2
        lda     #' '
NM2:    jsr     FNCHR
        inx
        cpx     #8
        bne     NM1
        rts
; HSTR -- HTXT's string at X (0 ends it) into the row
HSTR:   lda     HTXT,x
        beq     HS9
        jsr     FNCHR
        inx
        bne     HSTR
HS9:    rts
; FNSPC1 -- X copies of A (the tail's FNSPC appends spaces)
; DEC3 / DEC2 -- A as 3 / 2 digits
DEC3:   ldy     #'0'-1
D3A:    iny
        sec
        sbc     #100
        bcs     D3A
        adc     #100
        pha
        tya
        jsr     FNCHR
        pla
        jmp     DEC2
DEC2:   ldy     #'0'-1
D2A:    iny
        sec
        sbc     #10
        bcs     D2A
        adc     #10
        pha
        tya
        jsr     FNCHR
        pla
        clc
        adc     #'0'
        jmp     FNCHR

        INCLUDE "blit.inc"

DSTART:
        INCLUDE "cat.inc"
        INCLUDE "catshop.inc"
HTXT:
DONETXT: DB     "DONE",0
SHTXT:  DB      "SHOP R",0
CASHTXT: DB     "CASH ",0
WAITTXT: DB     "DONE: WAIT",0
XTXT:   DB      " X",0
OWNTXT: DB      "OWN ",0
ROVTXT: DB      "ROUND OVER",0
GOVTXT: DB      "GAME OVER",0
NOBTXT: DB      "NOBODY",0
; DECN's powers: 8, 4, 2, 1 times each of 1000000 ... 10 (24-bit)
PWRL:   DB      0,0,128,64,0,128,64,160,128,64,32,16,64,160,208,232,32,144,200,100,80,40,20,10
PWRH:   DB      18,9,132,66,53,26,13,134,56,156,78,39,31,15,7,3,3,1,0,0,0,0,0,0
PWRU:   DB      122,61,30,15,12,6,3,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
; the shop's stock planes 0-3
SHPLO:  DB      (FNTEXT+0*$80)&$FF,(FNTEXT+1*$80)&$FF,(FNTEXT+2*$80)&$FF,(FNTEXT+3*$80)&$FF
SHPHI:  DB      (FNTEXT+0*$80)>>8,(FNTEXT+1*$80)>>8,(FNTEXT+2*$80)>>8,(FNTEXT+3*$80)>>8
        END
