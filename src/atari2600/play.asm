; play.asm -- bank 6: the input scan, sound, and the screens' logic (which
; screen shows; the name wheel, the room list, the waiting room). Hopped to
; every frame in the overscan, before the link. FujiBlast's play bank.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"
        INCLUDE "snddefs.inc"
        INCLUDE "scrpos.inc"

NWEAP   EQU     N_WEAPONS
NITEMS  EQU     N_ITEMS

        ORG     $1000
PENTRY: jsr     INPUT
        lda     INCUR           ; the RESET switch: start over (the socket is
        and     #IN_RESET       ;   closed at boot; the name gets the seat back)
        beq     PE_A
        lda     INPREV
        and     #IN_RESET
        bne     PE_A
        jmp     RESTART
PE_A:   lda     TKN             ; the talk's clock: a tick every other
        beq     PE_A0           ;   frame (TKSTART: ui.asm starts it); at
        cmp     #TKSTART        ;   0 the HUD's row again
        beq     PE_A0
        lda     MFRAME
        lsr     a
        bcc     PE_A0
        dec     TKN
        bne     PE_A0
        lda     RFLAGS
        ora     #RF_HUD
        sta     RFLAGS
PE_A0:  lda     FNACKS          ; a transaction out: no screen logic now (its
        cmp     FNSEQ           ;   stores would be lost; the input's edges
        beq     PE_A1           ;   wait: INPREV kept)
        lda     #ENWORK
        sta     MENT
        jmp     PE_B
PE_A1:  jsr     DIRECT
        jsr     ROSTER
        jsr     FIELDUI
        jsr     SHOPIN
        lda     #ENWORK
        sta     MENT
        lda     MSCR            ; the settings, the name keyboard, every
        cmp     #SN_SET         ;   frame (those banks read the input: they
        beq     PE_T            ;   keep INPREV); the field's HUD, when it
        cmp     #SN_NAME        ;   changed
        beq     PE_K
        ldx     INCUR
        stx     INPREV
        cmp     #SN_FIELD
        bne     PE_B
        lda     RFLAGS          ; (loading: no rows yet)
        and     #RF_LOAD
        bne     PE_B
        lda     RFLAGS
        and     #RF_HUD
        bne     PE_H
        lda     MSEL
        and     #$07            ; (rows still due: HUD_ROWS; or a phrase
        bne     PE_H            ;   scrolls: every 4th frame, the overscan's
        lda     TKN             ;   time is the settles' too)
        beq     PE_B
        lda     MFRAME
        and     #3
        bne     PE_B
PE_H:   lda     #BKUI
        jmp     MGOTO
PE_T:   lda     #BKSET
        jmp     MGOTO
PE_K:   lda     #BKKEYS
        jmp     MGOTO
PE_B:
        INCLUDE "next.inc"
RESTART: lda    #ENCOLD
        sta     MENT
        lda     #BKBOOT
        jmp     MGOTO

; ---------------------------------------------------------------- sound
; TUNE -- tune A from its start (0: none)
TUNE:   sta     SNDT
        lda     #1
        sta     SNDC
        lda     #0
        sta     AUDV1
        rts
; CUE -- effect A, unless one plays (a UI tick cuts nothing); FX -- now
CUE:    ldx     SNDE
        bne     CU9
FX:     sta     SNDE
CU9:    rts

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
        lda     MSEL            ; the keyboard (keys.asm): done?
        cmp     #KDONE
        bne     DRA9
        jmp     WHDONE
DRA9:   rts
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
        cmp     #SN_WAIT        ; (the room's settings are the room's too)
        bne     DRSET
        ldx     MSCR
        cpx     #SN_SET
        bne     DRSET
        txa
DRSET:  cmp     MSCR
        bne     DR6
        rts
DR6:    sta     MSCR
        jsr     SCRTUNE
        lda     #0              ; (a phrase is the field's alone)
        sta     TKN
        lda     MSCR
        cmp     #SN_FIELD
        bne     DR7
        ldx     #0              ; (the field's UI bits: none -- a text
        stx     MSEL            ;   screen left its cursor there; no
        stx     TKN             ;   phrase, none being copied)
        lda     #TKCB&$FF
        sta     CBD
        stx     CBD+1
        txa
        ldy     #FB_POKE
        jsr     FBLIT
        ldx     #$FF            ; (the R below asks for the whole field)
        stx     TV
        lda     #(BKSCR<<4)|ENLEAVE ; the 36 columns off first: the screens
        bne     DR8             ;   bank's blank frame hands on to the field's
DR7:    lda     #(BKSCR<<4)|ENENTER
DR8:    sta     MRET            ; (the new screen asks for the whole state as
        rts                     ;   it is set up: screens.asm SETUP, SRST)
; SCRTUNE -- a new screen's tune: the room's, the shop's, the results' (won
; or over); the field's: none
SCRTUNE: lda    MSCR
        ldx     #MUS_TITLE
        cmp     #SN_WAIT
        beq     ST1
        ldx     #MUS_SHOP
        cmp     #SN_SHOP
        beq     ST1
        cmp     #SN_RESULT
        bne     ST2
        ldx     #MUS_WIN
        lda     PHASE
        cmp     #PH_GAMEOVER
        bne     ST1
        ldx     #MUS_OVER
ST1:    txa
        jmp     TUNE
ST2:    cmp     #SN_FIELD
        bne     ST9
        lda     #0
        jmp     TUNE
ST9:    rts
; the phase's screen (M1: the field is a text stub, SN_FIELD's place later)
PHSCR:  DB      SN_WAIT,SN_SHOP,SN_FIELD,SN_FIELD,SN_FIELD,SN_RESULT,SN_RESULT

WI      EQU     POOL+21         ; (the items line's and the targets' scratch)

; WHDONE -- the name is set (the keyboard's OK: keys.asm): the room, or the
; list of them.
WHDONE: lda     #SFX_UI_GO
        jsr     FX
        lda     #0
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
; in ROOM: emptied, then the list asked for again), fire joins it. The bar
; on the cursor's row is the screens bank's.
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
        cpx     #ROOMN
        bcs     RM2
        stx     MSEL
RMR:    lda     #SFX_UI_TICK
        jsr     CUE
        lda     LFLAGS
        ora     #LF_LIST
        sta     LFLAGS
        lda     #ROOMB&$FF      ; (no room under the cursor until the list
        sta     CBD             ;   says: fire waits for its id)
        lda     #ROOMB>>8
        sta     CBD+1
        lda     #0
        tax
        ldy     #FB_POKE
        jmp     FBLIT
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
        lda     #SFX_UI_GO
        jsr     FX
        lda     #SN_CONN
        jmp     DRSET
RM9:    rts

; ---------------------------------------------------------------- the shop
; SHOPIN -- the shop's input (its rows are the shop bank's, in the vblank:
; AIMH says which are due, shopcom.inc)
SHOPIN: lda     MSCR
        cmp     #SN_SHOP
        beq     SHI0
        rts
SHI0:   jsr     SHNEW
SHIN:   lda     RFLAGS          ; a state: its rows; the clock: row 0
        and     #RF_STATE
        beq     SI1
        lda     AIMH
        ora     #SH_RS|SH_R1
        sta     AIMH
SI1:    lda     RFLAGS
        and     #RF_TIMER
        beq     SI2
        lda     AIMH
        ora     #SH_RS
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
SI0A:   cmp     MSHOW
        beq     SIUS
        dec     MSEL            ; in the window: the bar moves (the vblank's)
SIBAR:  lda     AIMH
        ora     #SH_BAR
        sta     AIMH
        bne     SI3
SIUS:   dec     MSEL            ; at its top: the list moves (all its rows,
        dec     MSHOW           ;   which draw the bar)
SI3L:   lda     AIMH
        and     #$F0
        sta     AIMH
SI3:    lda     AIMH            ; (the pick's row)
        ora     #SH_RS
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
        txa
        sec
        sbc     MSHOW
        cmp     #SHOPN
        bcs     SIDS
        inc     MSEL            ; in the window: the bar moves
        bne     SIBAR
SIDS:   inc     MSEL            ; past its bottom: the list moves
        inc     MSHOW
        jmp     SI3L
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
        INCLUDE "shopcom.inc"

; ---------------------------------------------------------------- the room
; ROSTER -- the waiting room: the seats' marks when they change (host '*',
; me '>'); the host's fire starts the game.
ROSTER: lda     MSCR
        cmp     #SN_WAIT
        bne     RO9
RO1:    lda     #IN_SELECT      ; SELECT: the room's settings
                                ; (the seats' marks: screens.asm SMARKS)
        jsr     PRESS
        beq     RO1A
        lda     #SN_SET
        jsr     DRSET
        lda     INCUR           ; (the press is used: the settings bank would
        sta     INPREV          ;   see it again this frame)
        rts
RO1A:   ldx     MYSEAT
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
        lda     #SFX_UI_GO
        jmp     FX
RO9:    rts

; ---------------------------------------------------------------- the field
; FIELDUI -- my aim on my turn, the items line, the defence window (the
; HUD is the UI bank's).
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
FU0:    jmp     AIM
FU9:    rts

; AIM -- the defence window, or my turn: left/right turn the barrel (up
; toward 180: left), up/down the power by 5; held past 16 frames they step
; every other frame; SELECT the next weapon I own. The button is armed when
; it goes down and fires when it is let go -- down meanwhile opens the items
; line instead. The aim goes to the server every 8 frames while it changes.
; MSEL holds the field's UI_* bits; MSHOW the drive's repeat clock.
UI_ARM  EQU     $80             ; the button is down: it fires when let go
UI_TURN EQU     $40             ; my turn has begun (its set-up is done)
UI_DEF  EQU     $20             ; the defence window is open
UI_ISTOP EQU    $10             ; SELECT's ITEMS stop: the button opens the line
TURNCUE EQU     120             ; frames YOUR TURN! shows
IDONE   EQU     $FE             ; (the defence window's last entry: DONE)
MYTURN: lda     PHASE           ; Z set: it is my turn to aim
        cmp     #PH_AIM
        bne     MT9
        lda     TURN
        cmp     MYSEAT
MT9:    rts
AIM:    jsr     DEFENDING
        bne     AMQ0
        jmp     DEFWIN
AMQ0:   lda     MSEL            ; the window closed: its line too
        and     #UI_DEF
        beq     AMQ1
        lda     MSEL
        and     #(~UI_DEF)&$FF
        sta     MSEL
        jsr     ICLOSE
AMQ1:   jsr     MYTURN
        beq     AMT
        lda     MSEL            ; not my turn: the turn's state goes
        and     #UI_TURN|UI_ARM|UI_ISTOP
        beq     AMQ9
        lda     MSEL
        and     #(~(UI_TURN|UI_ARM|UI_ISTOP))&$FF
        sta     MSEL
        jsr     ICLOSE
AMQ9:   rts
AMT:    lda     MSEL            ; my turn begins: no guidance yet
        and     #UI_TURN
        bne     AMT1
        lda     MSEL
        ora     #UI_TURN
        and     #(~UI_ARM)&$FF
        sta     MSEL
        lda     #$FF
        ldx     #IGUIDEB&$FF
        jsr     IPOKE
        lda     #$FF
        ldx     #ITARGB&$FF
        jsr     IPOKE
        jsr     ICLOSE
        lda     #TURNCUE        ; YOUR TURN! in the HUD's first row a while
        sta     MSHOW
        lda     #SFX_UI_TURN
        jsr     FX
AMT1:   lda     MSHOW           ; (the cue's clock: then the name again)
        beq     AMT1A
        lda     IMENU
        bne     AMT1A
        dec     MSHOW
        bne     AMT1A
        lda     RFLAGS
        ora     #RF_HUD
        sta     RFLAGS
AMT1A:  lda     IMENU
        beq     AMT2
        jmp     ITEMS
AMT2:   lda     MSEL            ; at SELECT's ITEMS stop the button opens
        and     #UI_ISTOP       ;   the items line (no shot from here)
        beq     AMT2W
        lda     #IN_FIRE
        jsr     PRESS
        beq     AM0
        jmp     IOPEN
AMT2W:  lda     INCUR           ; the button
        and     #IN_FIRE
        beq     AMT4
        lda     #IN_FIRE
        jsr     PRESS
        beq     AMT3
        lda     MSEL
        ora     #UI_ARM
        sta     MSEL
AMT3:   lda     MSEL
        and     #UI_ARM
        beq     AM0             ; (held since before: as if up)
        lda     #IN_DOWN
        jsr     PRESS
        beq     AMT9            ; (held: the stick waits)
        lda     MSEL
        and     #(~UI_ARM)&$FF
        sta     MSEL
        jmp     IOPEN
AMT4:   lda     MSEL            ; let go: armed, it fires
        and     #UI_ARM
        beq     AM0
        lda     LACT
        bne     AMT9            ; (an action out: next frame)
        lda     MSEL
        and     #(~UI_ARM)&$FF
        sta     MSEL
        lda     #ACT_FIRE
        sta     LACT
        lda     LF2
        and     #(~LF_AIM)&$FF
        sta     LF2
AMT9:   rts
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
        beq     AM8B
        rts
AM8B:   lda     #IN_SELECT      ; SELECT: the next weapon I own; past the
        jsr     PRESS           ;   last, the ITEMS stop (when the line
        beq     AM8S            ;   has anything), then the first again
        ldx     WEAPON
        lda     MSEL
        and     #UI_ISTOP
        beq     AMS0
        eor     MSEL            ; (from the stop: weapon 0 on)
        sta     MSEL
        ldx     #$FF
AMS0:   ldy     #NWEAP
AMS1:   inx
        cpx     #NWEAP
        bcc     AMS2
        lda     #I_NONE         ; past the last: the stop, if items
        ldx     #1
        jsr     NEXTITEM
        cmp     #I_NONE
        beq     AMS1Z
        lda     MSEL
        ora     #UI_ISTOP
        sta     MSEL
        jmp     AMS4
AMS1Z:  ldy     #NWEAP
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
        cpx     #0              ; (the mini missile: always)
        beq     AMS3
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
AMS4:   lda     #SFX_UI_TICK
        jsr     CUE
        lda     RFLAGS
        ora     #RF_HUD
        sta     RFLAGS
        rts
AM8S:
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

; ---------------------------------------------------------------- items
; DEFENDING -- Z set: the defence window is mine (its phase, my seat says
; it may defend and is not done)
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
; DEFWIN -- the defence window: its items line opens at once (defences,
; then DONE)
DEFWIN: lda     MSEL            ; (two frames: the cue, then the line)
        and     #UI_DEF
        bne     DW1
        lda     MSEL
        ora     #UI_DEF
        sta     MSEL
        lda     #SFX_UI_TURN
        jmp     FX
DW1:    lda     IMENU
        beq     DW2
        jmp     ITEMS
DW2:    lda     #I_NONE
        ldx     #1
        jsr     NEXTITEM
        ldx     #IITEMB&$FF
        jsr     IPOKE
        lda     #IM_ITEM
        jmp     IMSET
; ITEMS -- the items line has the stick and the button
ITEMS:  lda     IMENU
        cmp     #IM_ITEM
        beq     IT0
        jmp     IT20
IT0:    lda     #IN_DOWN        ; down: closed (not the defence window's)
        jsr     PRESS
        beq     IT1
        jsr     DEFENDING
        beq     IT1
        jmp     ICLOSE
IT1:    ldx     #$FF            ; left/right: the item before / after
        lda     #IN_LEFT
        jsr     PRESS
        bne     IT3
        ldx     #1
        lda     #IN_RIGHT
        jsr     PRESS
        beq     IT5
IT3:    txa                     ; (CUE spends X: the way to step)
        pha
        lda     #SFX_UI_TICK
        jsr     CUE
        pla
        tax
        lda     IITEM
        jsr     NEXTITEM
        ldx     #IITEMB&$FF
        jsr     IPOKE
        jmp     IHUD
IT5:    lda     #IN_FIRE        ; the button: use it
        jsr     PRESS
        beq     IT9
        lda     LACT
        bne     IT9
        lda     #SFX_UI_SELECT
        jsr     FX
        lda     IITEM
        cmp     #IDONE
        bne     IT6
        lda     #ACT_DONE       ; the defence window: done
        sta     LACT
        jmp     ICLOSE
IT6:    cmp     #NITEMS
        bcs     IT9
        jsr     DEFENDING
        beq     IT8
        lda     IITEM
        cmp     #I_AUTOPILOT+1
        bcs     IT7
        ldx     #IGUIDEB&$FF    ; guidance: the next shot's, then its target
        jsr     IPOKE
        lda     ITARGET
        ldx     #1
        jsr     NEXTTARG
        ldx     #ITARGB&$FF
        jsr     IPOKE
        lda     #IM_TARG
        jmp     IMSET
IT7:    cmp     #I_FUEL
        bne     IT8
        lda     #IM_DRIVE
        jmp     IMSET
IT8:    lda     IITEM           ; the rest: used now
        sta     LARG
        lda     #ACT_USE
        sta     LACT
        jsr     DEFENDING
        beq     IT9
        lda     IITEM
        cmp     #I_PARACHUTE    ; (a chute or the fuse: on/off, the line stays)
        beq     IT9
        cmp     #I_IMPACT_FUSE
        beq     IT9
        jmp     ICLOSE
IT9:    rts
IT20:   cmp     #IM_TARG
        bne     IT30
        ldx     #$FF            ; the target: left/right the one before / after
        lda     #IN_LEFT
        jsr     PRESS
        bne     IT21
        ldx     #1
        lda     #IN_RIGHT
        jsr     PRESS
        beq     IT22
IT21:   lda     ITARGET
        jsr     NEXTTARG
        ldx     #ITARGB&$FF
        jsr     IPOKE
        jmp     IHUD
IT22:   lda     #IN_FIRE        ; the button: chosen
        jsr     PRESS
        beq     IT9
        jmp     ICLOSE
IT30:   lda     INCUR           ; drive: left/right held, an ACT_DRIVE every
        and     #IN_LEFT|IN_RIGHT ;   8 frames; the button: done
        beq     IT31
        inc     MSHOW
        lda     MSHOW
        and     #7
        cmp     #1
        bne     IT32
        lda     LACT
        bne     IT32
        lda     INCUR
        and     #IN_RIGHT
        beq     IT30A
        lda     #1
IT30A:  sta     LARG
        lda     #ACT_DRIVE
        sta     LACT
        bne     IT32
IT31:   sta     MSHOW
IT32:   lda     #IN_FIRE
        jsr     PRESS
        beq     IT9
; ICLOSE / IOPEN / IMSET -- the items line closed; opened on the first item
; I own (if any); set to A. The HUD again.
ICLOSE: lda     MSEL            ; (back to the weapon from the ITEMS stop)
        and     #(~UI_ISTOP)&$FF
        sta     MSEL
        lda     #0              ; (the drive's clock: not a cue's)
        sta     MSHOW
        lda     #IM_OFF
IMSET:  ldx     #IMENUB&$FF
        jsr     IPOKE
IHUD:   lda     RFLAGS
        ora     #RF_HUD
        sta     RFLAGS
        rts
IOPEN:  lda     #I_NONE
        ldx     #1
        jsr     NEXTITEM
        cmp     #I_NONE
        beq     IT9
        ldx     #IITEMB&$FF
        jsr     IPOKE
        lda     #IM_ITEM
        bne     IMSET
; IPOKE -- the items line's byte X (plane 3, 124-127: its low byte) = A
IPOKE:  stx     CBD
        ldx     #IMENUB>>8
        stx     CBD+1
        ldx     #0
        ldy     #FB_POKE
        jmp     FBLIT
; NEXTITEM -- the item after A (X 1) or before it (X $FF) that the line
; offers: one I own (not the defence computer: it works by itself; the
; defence window: defences alone, and DONE last). A = it, or I_NONE.
NEXTITEM: cmp   #IDONE
        bne     NX1
        lda     #NITEMS         ; (DONE: the index after the items)
NX1:    sec
        sbc     #NWEAP          ; (I_NONE: past the end, so +1 is the first)
        cmp     #16
        bcc     NX2
        lda     #15
NX2:    sta     WI
        stx     MTMP2
        lda     #16
        sta     NXN
        lda     #1              ; what the line offers: IOFF's bit 0, or in
        sta     NXD             ;   the defence window bit 1
        jsr     DEFENDING
        bne     NX3
        asl     NXD
NX3:    lda     WI
        clc
        adc     MTMP2
        and     #15
        sta     WI
        tax
        lda     IOFF,x
        and     NXD
        beq     NX8
        cpx     #NITEMS-NWEAP   ; DONE (the window's): no stock to ask
        bcs     NX6
        ldy     IOBY,x          ; owned?
        lda     OWNED,y
        and     IOBI,x
        beq     NX8
NX6:    lda     IOIT,x
        rts
NX8:    dec     NXN
        bne     NX3
        lda     #I_NONE
        rts
NXN     EQU     POOL+22
NXD     EQU     POOL+24         ; (NEXTITEM: DEFENDING's flags)
WI2     EQU     POOL+23
; NEXTTARG -- the seat after A (X 1) or before it (X $FF): alive, not mine;
; A = it, or $FF
NEXTTARG: sta   WI
        stx     MTMP2
        ldy     #10
NT1:    lda     WI
        clc
        adc     MTMP2
        bpl     NT2
        lda     #9
NT2:    cmp     #10
        bcc     NT3
        lda     #0
NT3:    sta     WI
        tax
        cpx     MYSEAT
        beq     NT4
        lda     TX,x
        bmi     NT5
NT4:    dey
        bne     NT1
        lda     #$FF
        rts
NT5:    txa
        rts

        INCLUDE "blit.inc"

DSTART:
BIT8P:  DB      1,2,4,8,16,32,64,128
; NEXTITEM's: index 0-14 the items 33-47, 15 DONE: offered (1 the line, 2
; the defence window), OWNED's byte and bit, the item
IOFF:   DB      1,1,1,1,1,1,3,3,3,3,3,3,3,0,3,2
IOBY:   DB      4,4,4,4,4,4,4,5,5,5,5,5,5,5,5,0
IOBI:   DB      2,4,8,16,32,64,128,1,2,4,8,16,32,64,128,0
IOIT:   DB      33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,254
        INCLUDE "catsort.inc"   ; (the shop's list: SHLEN, SHAT)

        END
