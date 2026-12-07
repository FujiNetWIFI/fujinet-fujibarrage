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
        lda     INCUR
        sta     INPREV
        lda     #ENWORK         ; on to the link
        sta     MENT
        lda     #BKNET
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
PHSCR:  DB      SN_WAIT,SN_SHOP,SN_PLAY,SN_PLAY,SN_PLAY,SN_RESULT,SN_RESULT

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

        INCLUDE "blit.inc"

DSTART:
WHEELCH: DB     "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
ROW12:  DB      0,12,24,36,48,60,72,84,96,108,120,132,144,156,168,180,192
        END
