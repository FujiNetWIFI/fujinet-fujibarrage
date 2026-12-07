; ui.asm -- bank 9: the field's HUD, its three rows composed by the cart
; when they changed (RF_HUD), with the items' names. From the play bank's
; hop (the field's controls are there), on to the shot player or the link.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"

        ORG     $1000
UENTRY: jsr     TALKTK          ; the talk's clock first (its window)
        lda     RFLAGS          ; asked: all three rows due (MSEL's bits
        and     #RF_HUD         ;   0-2 on the field)
        beq     UE1
        eor     RFLAGS
        sta     RFLAGS
        lda     MSEL
        ora     #HUD_ROWS
        sta     MSEL
UE1:    lda     LACT            ; (an action waits to go: the link first)
        bne     UE9
        bit     TIMINT          ; a row while there is time for one (the
        bmi     UE9             ;   cart composes it: a frame's overscan
        lda     INTIM           ;   holds one or two)
        cmp     #HUDT
        bcc     UE9
        lda     MSEL
        and     #HUD_ROWS
        beq     UE9
        jsr     HUD
        jmp     UE1
UE9:    lda     #ENWORK
        sta     MENT
        INCLUDE "next.inc"

; ---------------------------------------------------------------- talk
; The phrase (player.asm OPTALK: "NAME: text" in PB_NAMES from TKBASE, TKL
; long) scrolls across row 14: TLEAD ticks on its first 12 characters, then
; one character every 4 ticks, TTAIL on its last 12. TKN is its clock (the
; play bank ticks it every other frame; TKSTART: a new one, timed here); a
; window is drawn when it moves (TKS: the one drawn).
TLEAD   EQU     20
TTAIL   EQU     15
TSHORT  EQU     30              ; (12 or fewer: the lead and tail and this)
TKTT    EQU     8               ; ticks a window's PATH blit and the hops after
TALKTK: lda     TKN
        beq     TK9
        cmp     #TKSTART
        bne     TK1
        jsr     TKTOT           ; a new phrase: its clock, its first window
        sta     TKN
        jmp     TKDRAW
TK1:    lda     TKL
        beq     TK9             ; (a short one, drawn once by the op)
        jsr     TKSPOS          ; its window moved?
        cmp     TKS
        beq     TK9
        bit     TIMINT
        bmi     TK9
        lda     INTIM
        cmp     #TKTT
        bcs     TKDRAW
TK9:    rts
; TKDRAW -- the phrase's window as its clock has it, into row 14
TKDRAW: jsr     TKSPOS
        sta     MTMP2
        lda     #PB_NAMES
        sta     FNRSEL+FH_PATHO
        lda     #HUDROW
        sta     CBD
        lda     #0
        sta     CBD+1
        lda     TKL
        sec
        sbc     MTMP2
        cmp     #FNTCOL
        bcc     TD1
        lda     #FNTCOL
TD1:    sta     CBC
        lda     MTMP2
        clc
        adc     #TKBASE
        ldx     #0
        ldy     #FB_PATH
        jsr     FBLIT
        lda     #TKSB&$FF       ; (the window drawn: TKS)
        sta     CBD
        lda     #TKSB>>8
        sta     CBD+1
        lda     MTMP2
        ldx     #0
        ldy     #FB_POKE
        jmp     FBLIT
; TKTOT -- A = the phrase's whole clock
TKTOT:  lda     TKL
        sec
        sbc     #FNTCOL
        bcc     TT0
        beq     TT0
        asl     a
        asl     a
        adc     #TLEAD+TTAIL
        rts
TT0:    lda     #TLEAD+TTAIL+TSHORT
        rts
; TKSPOS -- A = the window's first character now: 0 through the lead, then
; one more each 4 ticks, at most TKL - 12
TKSPOS: jsr     TKTOT
        sec
        sbc     TKN
        sec
        sbc     #TLEAD
        bcc     TS0
        lsr     a
        lsr     a
        clc
        adc     #1
        sta     MTMP
        lda     TKL
        sec
        sbc     #FNTCOL
        bcc     TS0
        cmp     MTMP
        bcc     TS9
        lda     MTMP
TS9:    rts
TS0:    lda     #0
        rts

; MYTURN -- Z set: it is my turn to aim. DEFENDING -- Z set: the defence
; window is mine. (The play bank's twins.)
MYTURN: lda     PHASE
        cmp     #PH_AIM
        bne     MT9
        lda     TURN
        cmp     MYSEAT
MT9:    rts
DEFENDING: lda  PHASE
        cmp     #PH_DEFENSE
        bne     DF9
        lda     MYSEAT
        cmp     #10
        bcs     DF8
        lda     MYFL
        and     #PF_DEFENSE|PF_DONE
        cmp     #PF_DEFENSE
DF9:    rts
DF8:    lda     #1
        rts
IDONE   EQU     $FE
WI      EQU     POOL+21
NXN     EQU     POOL+22


; ---------------------------------------------------------------- HUD
HUD_ROWS EQU    $07             ; (MSEL on the field: rows 14, 15, 16 due)
UI_ISTOP EQU    $10             ; (play.asm's: SELECT's ITEMS stop)
HUDT    EQU     22              ; ticks a row and the hops after it take
; HUD -- the first row due of the three, composed by the cart:
;   14  the shooter's name (the names store, through the window), energy
;       (the defence window: DEFENCES and its clock)
;   15  A angle  P power (power: mine only); the items line: what it does
;   16  the weapon's name; the items line: the item, the target, FUEL
HUD:    lda     MSEL
        lsr     a
        bcs     HUD14
        lsr     a
        bcs     HUD15
        lda     MSEL            ; row 16
        and     #(~4)&$FF
        sta     MSEL
        jmp     HD16
HUD15:  lda     MSEL
        and     #(~2)&$FF
        sta     MSEL
        jsr     DEFENDING       ; (no shooter, not defending: blank)
        beq     HD15J
        ldx     TURN
        cpx     #10
        bcc     HD15J
        lda     #HUDROW+1
        jmp     BLANKROW
HD15J:  jmp     HD15
HUD14:  lda     MSEL
        and     #(~1)&$FF
        sta     MSEL
        jsr     DEFENDING
        bne     HD00
        lda     #HUDROW
        jsr     FNROWA
        ldx     #DEFTXT-HTXT
        jsr     HSTR
        lda     TIMER
        jsr     DEC2
        lda     #0
        sta     FNRSEL+FH_TEND
        rts
HD00:   lda     TKN             ; a phrase up: its window (a short one, drawn
        beq     HD0N            ;   by the op: left alone)
        lda     TKL
        beq     HD0S
        jmp     TKDRAW
HD0S:   rts
HD0N:   ldx     TURN
        cpx     #10
        bcc     HD1
        lda     #HUDROW         ; no shooter: a blank row
BLANKROW: jsr   FNROWA
        lda     #0
        sta     FNRSEL+FH_TEND
        rts
HD1:    jsr     MYTURN          ; my turn's first frames: YOUR TURN!
        bne     HD1A
        lda     MSHOW
        beq     HD1A
        lda     IMENU
        bne     HD1A
        lda     #HUDROW
        jsr     FNROWA
        ldx     #TURNTXT-HTXT
        jsr     HSTR
        lda     #0
        sta     FNRSEL+FH_TEND
        rts
HD1A:   lda     TURN            ; the name: PB_NAMES[turn * 8], 8 bytes
        jsr     NAMEWIN
        lda     #HUDROW
        jsr     FNROWA
        jsr     NAME8
        lda     #' '
        jsr     FNCHR
        ldx     TURN
        lda     TEN,x
        jsr     DEC3
        lda     #0
        sta     FNRSEL+FH_TEND
        rts
; row 15
HD15:   lda     #HUDROW+1
        jsr     FNROWA
        ldx     IMENU           ; (the items line: what it does)
        beq     HD15A
        lda     IMTXT-1,x
        tax
        jsr     HSTR
        jmp     HD15E
HD15A:  lda     #'A'
        jsr     FNCHR
        jsr     MYTURN          ; (it loads A: ask first)
        php
        ldx     TURN
        lda     TA,x
        plp
        bne     HD4
        lda     AIMA
HD4:    jsr     DEC3
        lda     #' '
        jsr     FNCHR
        jsr     FNCHR
        lda     #'P'
        jsr     FNCHR
        jsr     MYTURN
        bne     HD5
        lda     AIMP
        ldx     AIMP+1
        jsr     DEC4
        jmp     HD6
HD5:    ldx     #4
        lda     #'-'
        jsr     FNSPC1
HD6:    lda     #' '            ; the wind: which way
        jsr     FNCHR
        lda     WINDH
        bmi     HD6A
        ora     WINDL
        beq     HD6B
        lda     #'>'
        bne     HD6C
HD6A:   lda     #'<'
        bne     HD6C
HD6B:   lda     #' '
HD6C:   jsr     FNCHR
HD15E:  lda     #0
        sta     FNRSEL+FH_TEND
        rts
; row 16: the weapon, or the items line's (no shooter, not defending: blank)
HD16:   jsr     DEFENDING
        beq     HD16Q
        ldx     TURN
        cpx     #10
        bcc     HD16Q
        lda     #HUDROW+2
        jmp     BLANKROW
HD16Q:  lda     #HUDROW+2
        jsr     FNROWA
        lda     IMENU
        cmp     #IM_TARG
        bne     HD16A
        lda     ITARGET         ; the target's name
        cmp     #10
        bcs     HD16E
        jsr     NAMEWIN
        jsr     NAME8
        jmp     HD16E
HD16A:  cmp     #IM_DRIVE
        bne     HD16B
        ldx     #FUELTXT-HTXT
        jsr     HSTR
        jmp     HD16E
HD16B:  cmp     #IM_ITEM
        bne     HD16C
        lda     IITEM
        cmp     #IDONE
        bne     HD8A
        ldx     #DONETXT-HTXT
        jsr     HSTR
        jmp     HD16E
HD16C:  jsr     MYTURN          ; my turn at SELECT's ITEMS stop
        bne     HD16W
        lda     MSEL
        and     #UI_ISTOP
        beq     HD16W
        ldx     #ISTXT-HTXT
        jsr     HSTR
        jmp     HD16E
HD16W:  jsr     MYTURN
        php
        lda     SWPN
        plp
        bne     HD7
        lda     WEAPON
HD7:    cmp     #NITEMS
        bcc     HD8
HD8A:   cmp     #NITEMS
        bcc     HD8
        lda     #0
HD8:    jsr     CNAME           ; its name, 12 characters
        ldy     #0
HD9:    lda     (BPTR),y
        jsr     FNCHR
        iny
        cpy     #12
        bne     HD9
HD16E:  lda     #0
        sta     FNRSEL+FH_TEND
        rts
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
FNSPC1: jsr     FNCHR
        dex
        bne     FNSPC1
        rts

; DEC3 -- A as three digits; DEC4 -- A (low), X (high) as four.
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
DEC4:   sta     MTMP            ; thousands, by 16-bit subtraction
        stx     MTMP2
        ldy     #'0'-1
D4A:    iny
        lda     MTMP
        sec
        sbc     #1000&$FF
        tax
        lda     MTMP2
        sbc     #1000>>8
        bcc     D4B
        stx     MTMP
        sta     MTMP2
        bcs     D4A
D4B:    tya
        jsr     FNCHR
        lda     MTMP            ; under 1000: hundreds
        ldx     MTMP2
        ldy     #'0'-1
D4C:    iny
        sec
        sbc     #100
        pha
        txa
        sbc     #0
        tax
        pla
        bcs     D4C
        adc     #100
        pha
        tya
        jsr     FNCHR
        pla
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
HTXT:
DEFTXT: DB      "DEFENCES  ",0
IT1TXT: DB      "ITEM <> FIRE",0
IT2TXT: DB      "TARGET <>",0
IT3TXT: DB      "DRIVE <>",0
FUELTXT: DB     "FUEL",0
DONETXT: DB     "DONE",0
ISTXT:  DB      "ITEMS: FIRE",0
TURNTXT: DB     "YOUR TURN!",0
IMTXT:  DB      IT1TXT-HTXT,IT2TXT-HTXT,IT3TXT-HTXT
        END
