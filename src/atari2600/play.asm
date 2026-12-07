; play.asm -- bank 6: the input scan, sound, and the screens' logic (which
; screen shows; the name wheel, the room list, the waiting room). Hopped to
; every frame in the overscan, before the link. FujiBlast's play bank.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"

        ORG     $1000
PENTRY: jsr     SOUND
        jsr     INPUT
        lda     INCUR           ; the RESET switch: start over (the socket is
        and     #IN_RESET       ;   closed at boot; the name gets the seat back)
        beq     PE_A
        lda     INPREV
        and     #IN_RESET
        bne     PE_A
        jmp     RESTART
PE_A:   jsr     DIRECT
        jsr     ROSTER
        jsr     FIELDUI
        lda     INCUR
        sta     INPREV
        lda     #ENWORK         ; on to the player (a segment), or the link
        sta     MENT
        IF      TEST
        lda     #BKTEST         ; (TEST: the offline scene's step first)
        jmp     MGOTO
        ENDIF
        lda     LF2
        and     #LF_PLAY|LF_PNEW
        beq     PE_N
        lda     #BKPLYR
        jmp     MGOTO
PE_N:   lda     #BKNET
        jmp     MGOTO
RESTART: lda    #ENCOLD
        sta     MENT
        lda     #BKBOOT
        jmp     MGOTO

; ---------------------------------------------------------------- sound
SOUND:  rts                     ; (M5)

; ---------------------------------------------------------------- input
INPUT:  lda     SWCHA
        eor     #$FF
        lsr     a
        lsr     a
        lsr     a
        lsr     a               ; bit0 up, 1 down, 2 left, 3 right
        sta     INCUR
        lda     INPT4
        bmi     IN1
        lda     INCUR
        ora     #IN_FIRE
        sta     INCUR
IN1:    lda     SWCHB
        eor     #$FF
        and     #3
        asl     a
        asl     a
        asl     a
        asl     a
        asl     a
        ora     INCUR
        sta     INCUR
        rts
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

; ---------------------------------------------------------------- director
; DIRECT -- which screen should be showing; on a change, hand the display to
; its bank, and ask for the whole state again (what the new one shows).
DIRECT: lda     MSCR
        cmp     #SN_NAME
        bne     DRA
        jmp     WHEEL
DRA:    cmp     #SN_ROOMS
        bne     DRB
        jmp     ROOMS
DRB:    lda     LFLAGS
        and     #LF_LOST
        beq     DR1
        lda     MSCR            ; the link is dead: say so, then start over
        cmp     #SN_LOST
        bne     DRL1
        inc     MSEL
        bne     DRL2
        jmp     RESTART
DRL1:   lda     #0
        sta     MSEL
DRL2:   lda     #SN_LOST
        jmp     DRSET
DR1:    lda     RFLAGS          ; an error: the room is full or gone
        and     #RF_ERROR
        beq     DR1A
        lda     RFLAGS
        and     #(~RF_ERROR)&$FF
        sta     RFLAGS
        lda     #SN_LOST
        jmp     DRSET
DR1A:   lda     LFLAGS
        and     #LF_GOT
        bne     DR2
        lda     #SN_CONN
        jmp     DRSET
DR2:    ldx     PHASE
        lda     PHSCR,x
DRSET:  cmp     MSCR
        bne     DR6
        rts
DR6:    sta     MSCR
        cmp     #SN_FIELD
        bne     DR7
        ldx     #$FF            ; (the R below asks for the whole field)
        stx     TV
        lda     #(BKFIELD<<4)|ENENTER
        bne     DR8
DR7:    lda     #(BKSCR<<4)|ENENTER
DR8:    sta     MRET
        lda     LFLAGS          ; the new screen needs the whole state
        and     #LF_GOT
        beq     DR9
        lda     LFLAGS
        ora     #LF_RESYNC
        sta     LFLAGS
DR9:    rts
; the phase's screen (M1: the field is a text stub, SN_FIELD's place later)
PHSCR:  DB      SN_WAIT,SN_SHOP,SN_FIELD,SN_FIELD,SN_FIELD,SN_RESULT,SN_RESULT

; ---------------------------------------------------------------- name wheel
; WHEEL -- up/down turn the letter, fire adds it, left deletes, right (with
; at least two letters) is done. The name is in the planes (NAMEP: POKEs).
; MSEL = the wheel's letter; MSHOW = $FF: draw the row again.
WLEN    EQU     POOL+20
WI      EQU     POOL+21
WHEEL:  ldx     #0              ; the length
WH0:    lda     NAMEP,x
        beq     WH1
        inx
        cpx     #8
        bne     WH0
WH1:    stx     WLEN
        lda     #IN_UP
        jsr     PRESS
        beq     WH2
        inc     MSEL
        lda     MSEL
        cmp     #36
        bcc     WHR
        lda     #0
        sta     MSEL
        beq     WHR
WH2:    lda     #IN_DOWN
        jsr     PRESS
        beq     WH3
        dec     MSEL
        bpl     WHR
        lda     #35
        sta     MSEL
        bne     WHR
WH3:    lda     #IN_FIRE
        jsr     PRESS
        beq     WH4
        ldx     WLEN
        cpx     #8
        bcs     WHR
        ldy     MSEL
        lda     WHEELCH,y
        jsr     NPOKE
        jmp     WHR
WH4:    lda     #IN_LEFT
        jsr     PRESS
        beq     WH5
        ldx     WLEN
        beq     WHR
        dex
        lda     #0
        jsr     NPOKE
        jmp     WHR
WH5:    lda     #IN_RIGHT
        jsr     PRESS
        beq     WHD
        lda     WLEN
        cmp     #2
        bcc     WHD
        jmp     WHDONE
WHR:    lda     #$FF            ; something changed: draw the name again
        sta     MSHOW
WHD:    lda     MSHOW
        cmp     #$FF
        bne     WHX
        ldx     #0              ; (the length again: a press changed it)
WHD0:   lda     NAMEP,x
        beq     WHD1
        inx
        cpx     #8
        bne     WHD0
WHD1:   stx     WLEN
        lda     #0              ; the 8 cells of row 8, cols 2-9
        sta     WI
WHL:    ldx     WI
        cpx     WLEN
        bcs     WHL1
        lda     NAMEP,x         ; typed
        jmp     WHC
WHL1:   bne     WHL2            ; the candidate sits at the length
        ldy     MSEL
        lda     WHEELCH,y
        jmp     WHC
WHL2:   lda     #'.'
WHC:    pha
        lda     WI
        clc
        adc     #8*12+2
        sta     CBD
        lda     #0
        sta     CBD+1
        pla
        ldx     #0
        ldy     #FB_TCELL
        jsr     FBLIT
        inc     WI
        lda     WI
        cmp     #8
        bne     WHL
        lda     #0
        sta     MSHOW
WHX:    rts
; NPOKE -- NAME byte X = A
NPOKE:  pha
        txa
        clc
        adc     #NAMEB&$FF
        sta     CBD
        lda     #NAMEB>>8
        sta     CBD+1
        pla
        ldx     #0
        ldy     #FB_POKE
        jmp     FBLIT

; WHDONE -- the name is set: the room, or the list of them.
WHDONE: lda     #0
        sta     LREQ            ; the link may start
        sta     MSEL
        lda     ROOMP
        bne     WD4
        lda     #SN_ROOMS
        jmp     DRSET
WD4:    lda     #SN_CONN
        jmp     DRSET

; ---------------------------------------------------------------- room list
; ROOMS -- up/down move the cursor (the decoder keeps the cursor's room id
; in ROOM: ask for the list again), fire joins it.
ROOMS:  lda     #IN_UP
        jsr     PRESS
        beq     RM1
        lda     MSEL
        beq     RM1
        dec     MSEL
        jmp     RMR
RM1:    lda     #IN_DOWN
        jsr     PRESS
        beq     RM2
        ldx     MSEL
        inx
        cpx     #9
        bcs     RM2
        stx     MSEL
RMR:    lda     LFLAGS
        ora     #LF_LIST
        sta     LFLAGS
        lda     #$FF
        sta     MSHOW
        rts
RM2:    lda     #IN_FIRE
        jsr     PRESS
        beq     RM9
        lda     ROOMP
        beq     RM9
        lda     LFLAGS
        and     #LF_CONN
        beq     RM9
        lda     LFLAGS
        ora     #LF_HELLO
        sta     LFLAGS
        lda     #SN_CONN
        jmp     DRSET
RM9:    rts

; ---------------------------------------------------------------- the room
; ROSTER -- the waiting room: the seats' marks when they change (host '*',
; me '>'); the host's fire starts the game.
ROSTER: lda     MSCR
        cmp     #SN_WAIT
        bne     RO9
        lda     RFLAGS
        and     #RF_SEATS|RF_STATE
        beq     RO1
        lda     RFLAGS
        and     #(~(RF_SEATS|RF_STATE))&$FF
        sta     RFLAGS
        lda     #9
        sta     WI
RO0:    ldx     WI
        lda     #' '
        cpx     MYSEAT
        bne     RO0A
        lda     #'>'
RO0A:   cpx     HOST
        bne     RO0B
        lda     #'*'
RO0B:   pha
        lda     ROW12+3,x
        sta     CBD
        lda     #0
        sta     CBD+1
        pla
        ldx     #0
        ldy     #FB_TCELL
        jsr     FBLIT
        dec     WI
        bpl     RO0
RO1:    ldx     MYSEAT
        bmi     RO9
        cpx     HOST
        bne     RO9
        lda     LACT
        bne     RO9
        lda     #IN_FIRE
        jsr     PRESS
        beq     RO9
        lda     #ACT_START      ; a press starts the game
        sta     LACT
RO9:    rts

; ---------------------------------------------------------------- the field
; FIELDUI -- my aim on my turn; the HUD's rows when they changed.
FIELDUI: lda    MSCR
        cmp     #SN_FIELD
        bne     FU9
        lda     RFLAGS          ; (blank pictures coming: nothing to show on)
        and     #RF_LOAD
        bne     FU9
        lda     RFLAGS
        and     #RF_JOBS
        beq     FU0
        lda     PHASE           ; (a shot leaves the jobs for after it)
        cmp     #PH_SHOT
        bne     FU9
FU0:    jsr     AIM
        lda     RFLAGS
        and     #RF_HUD
        beq     FU9
        lda     RFLAGS
        and     #(~RF_HUD)&$FF
        sta     RFLAGS
        jmp     HUD
FU9:    rts

; AIM -- left/right turn the barrel (up toward 180: left), up/down the
; power by 5; held past 16 frames they step every other frame. FIRE fires;
; the aim goes to the server every 8 frames while it changes.
MYTURN: lda     PHASE           ; Z set: it is my turn to aim
        cmp     #PH_AIM
        bne     MT9
        lda     TURN
        cmp     MYSEAT
MT9:    rts
AIM:    jsr     MYTURN
        beq     AM0
        rts
AM0:    lda     INCUR
        and     #IN_UP|IN_DOWN|IN_LEFT|IN_RIGHT
        bne     AM1
        sta     AIMH
        beq     AM8
AM1:    inc     AIMH
        bne     AM2
        dec     AIMH
AM2:    lda     AIMH
        cmp     #1
        beq     AM3
        cmp     #16
        bcc     AM8
        lda     MFRAME
        and     #1
        bne     AM8
AM3:    lda     INCUR
        and     #IN_LEFT
        beq     AM4
        lda     AIMA
        cmp     #180
        bcs     AM4
        inc     AIMA
AM4:    lda     INCUR
        and     #IN_RIGHT
        beq     AM5
        lda     AIMA
        beq     AM5
        dec     AIMA
AM5:    lda     INCUR
        and     #IN_UP
        beq     AM6
        lda     AIMP            ; +5, at most 1000
        clc
        adc     #5
        tax
        lda     AIMP+1
        adc     #0
        cmp     #1000>>8
        bcc     AM5A
        bne     AM6
        cpx     #(1000&$FF)+1
        bcs     AM6
AM5A:   stx     AIMP
        sta     AIMP+1
AM6:    lda     INCUR
        and     #IN_DOWN
        beq     AM7
        lda     AIMP            ; -5, at least 0
        sec
        sbc     #5
        tax
        lda     AIMP+1
        sbc     #0
        bcc     AM7
        stx     AIMP
        sta     AIMP+1
AM7:    lda     LF2
        ora     #LF_AIM
        sta     LF2
        lda     RFLAGS
        ora     #RF_HUD
        sta     RFLAGS
AM8:    lda     LACT            ; one action at a time
        bne     AM9
        lda     #IN_SELECT      ; SELECT: the next weapon I own
        jsr     PRESS
        beq     AM8S
        ldx     WEAPON
        ldy     #NWEAP
AMS1:   inx
        cpx     #NWEAP
        bcc     AMS2
        ldx     #0
AMS2:   txa
        lsr     a
        lsr     a
        lsr     a
        sta     MTMP
        txa
        and     #7
        sta     MTMP2
        stx     WI
        ldx     MTMP
        lda     OWNED,x
        ldx     MTMP2
        and     BIT8P,x
        ldx     WI
        bne     AMS3
        dey
        bne     AMS1
        beq     AM9             ; (none: stay)
AMS3:   stx     LARG
        stx     WEAPON
        lda     #ACT_WEAPON
        sta     LACT
        lda     RFLAGS
        ora     #RF_HUD
        sta     RFLAGS
        rts
AM8S:   lda     #IN_FIRE
        jsr     PRESS
        beq     AM8A
        lda     #ACT_FIRE
        sta     LACT
        lda     LF2
        and     #(~LF_AIM)&$FF
        sta     LF2
        rts
AM8A:   lda     LF2
        and     #LF_AIM
        beq     AM9
        lda     MFRAME
        and     #7
        bne     AM9
        lda     #ACT_AIM
        sta     LACT
        lda     LF2
        and     #(~LF_AIM)&$FF
        sta     LF2
AM9:    rts

; HUD -- the three rows, composed by the cart:
;   14  the shooter's name (the names store, through the window), energy
;   15  A angle  P power (power: mine only)
;   16  the weapon's name
HUD:    ldx     TURN
        cpx     #10
        bcc     HD1
        ldx     #HUDROW         ; no shooter: blank rows
HD0:    txa
        jsr     FNROWA
        lda     #0
        sta     FNRSEL+FH_TEND
        inx
        cpx     #HUDROW+3
        bne     HD0
        rts
HD1:    lda     #PB_NAMES       ; the name: PB_NAMES[turn * 8], 8 bytes
        sta     FNRSEL+FH_PATHO
        lda     #WINB
        sta     CBD
        lda     #0
        sta     CBD+1
        lda     #8
        sta     CBC
        lda     TURN
        asl     a
        asl     a
        asl     a
        ldx     #0
        ldy     #FB_PPOKE
        jsr     FBLIT
        lda     #$FF            ; (the window is not the terrain's now)
        sta     TWIN
        lda     #HUDROW
        jsr     FNROWA
        ldx     #0
HD2:    lda     WIN,x
        bne     HD3
        lda     #' '
HD3:    jsr     FNCHR
        inx
        cpx     #8
        bne     HD2
        lda     #' '
        jsr     FNCHR
        ldx     TURN
        lda     TEN,x
        jsr     DEC3
        lda     #0
        sta     FNRSEL+FH_TEND
; row 15
        lda     #HUDROW+1
        jsr     FNROWA
        lda     #'A'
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
        lda     #0
        sta     FNRSEL+FH_TEND
; row 16: the weapon
        lda     #HUDROW+2
        jsr     FNROWA
        jsr     MYTURN
        php
        lda     SWPN
        plp
        bne     HD7
        lda     WEAPON
HD7:    cmp     #NITEMS
        bcc     HD8
        lda     #0
HD8:    sta     MTMP            ; * 12
        asl     a
        adc     MTMP
        asl     a
        asl     a
        tax
        ldy     #12
HD9:    lda     CNAMES,x
        jsr     FNCHR
        inx
        dey
        bne     HD9
        lda     #0
        sta     FNRSEL+FH_TEND
        rts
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
WHEELCH: DB     "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
ROW12:  DB      0,12,24,36,48,60,72,84,96,108,120,132,144,156,168,180,192
BIT8P:  DB      1,2,4,8,16,32,64,128
        END
