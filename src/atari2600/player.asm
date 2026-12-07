; player.asm -- bank 8: the shot player (docs/PROTOCOL.md, "Playing a
; segment"; the server's internal/view is the reference). A whole segment
; (LF_PNEW: the decoder put it in PB_SCRIPT and holds the link) is played a
; frame of its timeline at a time while the overscan's time lasts; a frame
; behind the clock is caught up later (the clock counts every picture). A
; SETTLE's columns go to the terrain bank (SPASS, in the next hop and the
; vblank's) and the script waits for them: the field is the settles' truth.
; At OP_END: D.
;
; Its cells overlay the decoder's (ZPLAY: nothing arrives while it plays).
; Between a shot's segments the tracks, the fireball, the flash and the
; talk's clock wait in PB_SAVE. Shown: two tracks (the missiles), a fireball
; (player 0), a flash (the sky), talk (the HUD's first row). Rollers,
; diggers, flows, dirt balls and beams show only as their settles; falls
; and deaths of the others wait for the state after the shot.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"
        INCLUDE "snddefs.inc"

PLMIN   EQU     12              ; ticks the overscan's hops after it need
VBRES   EQU     26              ; ticks the vblank keeps (FSETUP, home)
PRES    EQU     POOL+16         ; (this hop's: one of them)
FRCOST  EQU     8               ; ticks a frame's movement may take
OPCOST  EQU     11              ; ticks an op may take (but ARC)
ARCCOST EQU     11
PSCOST  EQU     12              ; ticks a segment's start may take (PREST)
TALKT   EQU     60              ; a short phrase's clock (2 frames a tick)
FW      EQU     40
TX_MARK EQU     $40
; a hop's scratch (the pool)
PAI     EQU     POOL+12         ; ARGS' index
PTK     EQU     POOL+13         ; an ARC's track: its cells' offset (0, TRKSZ)
PSL     EQU     POOL+14         ;   and its slot (0, 1)
PN      EQU     POOL+15         ; ARGS' count

        ORG     $1000
YENTRY: lda     MENT            ; the vblank's hop: frames while its time
        cmp     #ENVB           ;   lasts (FSETUP's kept), then the terrain
        bne     YE0             ;   bank's (ENJOBS: the field's vblank)
        lda     #VBRES
        sta     PRES
        jsr     PSTARTQ         ; (a segment may start here too)
        lda     LF2
        and     #LF_PLAY
        beq     YV9
        jsr     PLAYF
YV9:    lda     #ENJOBS
        sta     MENT
        lda     #BKTERR
        jmp     MGOTO
YE0:    lda     #PLMIN
        sta     PRES
        lda     LF2             ; a segment to start: this hop is its
        and     #LF_PNEW
        beq     YE1
        jsr     PSTARTQ
        jmp     YE9
YE1:    lda     LF2
        and     #LF_PLAY
        beq     YE9
        lda     PBEH            ; a picture went by: a frame more owed
        cmp     #$FF
        beq     YE2
        inc     PBEH
YE2:    jsr     PLAYF
YE9:    lda     #ENUNIT         ; the settles' columns, then the link
        sta     MENT
        lda     #BKTERR
        jmp     MGOTO

; ---- PLAYF: frames while the script is behind the clock and the time
; lasts (PRES: the ticks to keep). It returns from PL9. (No JSR depth to
; spare below it: a handler's GETP -> FBLIT.)
PLAYF:
PL1:    lda     PFL
        and     #PL_SET
        beq     PL2
        lda     TCOL            ; a settle's columns still being written
        cmp     TEND
        bcc     PL9
        lda     TCUR            ; written: the ops after its entries
        sta     PPC
        lda     PFL
        and     #(~PL_SET)&$FF
        sta     PFL
        jmp     PL4
PL2:    lda     PFL
        and     #PL_MID
        bne     PL4
        lda     PBEH
        beq     PL9
        lda     #FRCOST
        jsr     TIMEOK
        bcc     PL9
        dec     PBEH            ; a frame: everything moves, then its ops
        jsr     ANIM
        dec     PWAIT
        bne     PL1
        lda     PFL
        ora     #PL_MID
        sta     PFL
PL4:    lda     #OPCOST
        jsr     TIMEOK
        bcc     PL9
        jsr     GETP            ; the op
        cmp     #OP_ARC
        bne     PL5
        lda     #ARCCOST
        jsr     TIMEOK
        bcs     PL4A
        dec     PPC             ; (not now: next time)
PL9:    rts
PL4A:   lda     #OP_ARC
PL5:    cmp     #OPN
        bcc     PL6
        lda     #OP_END         ; (an op this client does not know: the end)
PL6:    tax
        lda     OPL,x
        sta     MTMP
        lda     OPH,x
        sta     MTMP2
        jmp     (MTMP)
PL1J:   jmp     PL1
; TIMEOK -- carry set: A ticks are left besides PRES
TIMEOK: sta     MTMP2
        bit     TIMINT
        bmi     TO8
        lda     INTIM
        sec
        sbc     PRES
        bcc     TO9
        cmp     MTMP2
        rts
TO8:    clc
TO9:    rts

; ---------------------------------------------------------------- the ops
OPEND:  lda     LF2             ; the segment is over: the next waits in
        and     #LF_LSEG        ;   PB_SAVE (the shot's last: nothing does)
        bne     OE9
        jsr     PSAVE
OE9:    lda     LF2
        and     #(~LF_PLAY)&$FF
        sta     LF2
        jmp     PACK
OPWAIT: jsr     GETP
        sta     PWAIT
        lda     PFL
        and     #(~PL_MID)&$FF
        sta     PFL
        jmp     PL1
; what is not shown: skipped
OPSK1:  lda     #1
        bne     SKIP
OPSK2:  lda     #2
        bne     SKIP
OPSK3:  lda     #3
        bne     SKIP
OPSK5:  lda     #5
        bne     SKIP
OPSK6:  lda     #6
        bne     SKIP
OPSK7:  lda     #7
        bne     SKIP
OPSK10: lda     #10
SKIP:   clc
        adc     PPC
        sta     PPC
        jmp     PL1
OPPATH: lda     #6              ; slot, style, x16, y16, n, steps
        jsr     SKIPN
        jsr     GETP
        jmp     SKIP
OPFLOW: lda     #3              ; kind, frames, hold, n, cells (x16, y8)
        jsr     SKIPN
        jsr     GETP
        sta     PN
        asl     a
        clc
        adc     PN
        jmp     SKIP
SKIPN:  clc
        adc     PPC
        sta     PPC
        rts
OPSTOP: jsr     GETP            ; slot: a track of ours ends
        and     #$0F
        cmp     #2
        bcs     OSTOP9
        tax
        ldy     TOFF,x
        lda     #0
        sta     T0N,y
OSTOP9: jmp     PL1

; ARC slot, style, x16, y16, vx24, vy24, ax16, ay16, n16: a track (slots
; 0-1; the server sends no more to this client). X and Y are 12.12 (x16 << 8);
; AX/AY go to the planes, straight from the script.
OPARC:  jsr     WINAT           ; its first 16 bytes in the window, at 0
        lda     WIN+0           ; the slot
        and     #$0F
        cmp     #2
        bcc     OA1
        lda     #18
        jmp     SKIP
OA1:    sta     PSL
        tax
        lda     TOFF,x
        sta     PTK
        tax                     ; (X: the track's cells)
        lda     #0
        sta     T0X,x
        sta     T0Y,x
        lda     WIN+2           ; x16, y16: X, Y = them << 8
        sta     T0X+1,x
        lda     WIN+3
        sta     T0X+2,x
        lda     WIN+4
        sta     T0Y+1,x
        lda     WIN+5
        sta     T0Y+2,x
        lda     WIN+6           ; vx24, vy24
        sta     T0VX,x
        lda     WIN+7
        sta     T0VX+1,x
        lda     WIN+8
        sta     T0VX+2,x
        lda     WIN+9
        sta     T0VY,x
        lda     WIN+10
        sta     T0VY+1,x
        lda     WIN+11
        sta     T0VY+2,x
        lda     PPC             ; (past slot, style, x, y, vx, vy)
        clc
        adc     #12
        sta     PPC
        lda     #PB_SCRIPT      ; AX, AY
        sta     FNRSEL+FH_PATHO
        lda     #4
        sta     CBC
        ldx     PSL
        lda     AXBL,x
        sta     CBD
        lda     AXBH,x
        sta     CBD+1
        lda     PPC
        ldx     #0
        ldy     #FB_PPOKE
        jsr     FBLIT
        lda     #4
        jsr     SKIPN
        jsr     GETP            ; n16: N = steps + 1, at most 255
        sta     PN
        jsr     GETP
        bne     OA4
        lda     PN
        cmp     #$FF
        bcc     OA5
OA4:    lda     #$FE
OA5:    clc
        adc     #1
        ldx     PTK
        sta     T0N,x
        jmp     PL1

OXOFF:  jmp     PL1
; EXPLODE x16, y16, rx, ry, kind, frames: the fireball (player 0, the
; blob: double width for a small one, quad for a big one) for its frames
OPEXP:  lda     #8
        jsr     ARGS
        lda     RAW+1
        ora     RAW+3
        bne     OXOFF            ; off the field
        lda     RAW+0
        cmp     #FW
        bcs     OXOFF
        ldx     #$15            ; NUSIZ0: double (16 clocks), missile 2
        ldy     #8+1            ; (its left: the pixel's middle - 8, and
        lda     RAW+4           ;   a wide player shows a clock late)
        cmp     #3
        bcc     OX1
        ldx     #$17            ; quad (32 clocks)
        ldy     #16+1
OX1:    stx     FBS
        sty     PN
        lda     RAW+0
        asl     a
        asl     a
        ora     #2
        sec
        sbc     PN
        bcs     OX2
        lda     #0
OX2:    sta     FBX
        lda     RAW+2           ; its top: the middle - 6
        sec
        sbc     #6
        bcs     OX3
        lda     #0
OX3:    cmp     #FROWS
        bcs     OXOFF
        sta     FBY
        lda     RAW+7
        bne     OX4
        lda     #1
OX4:    sta     FBN
        jmp     PL1

; SETTLE x16, n, frames, n entries: the terrain bank writes the columns (at
; once: frames only animate a fall), the script waits; its entries are in
; PB_SCRIPT here, so the terrain request points there.
OPSET:  lda     #4
        jsr     ARGS
        lda     PPC
        sta     TCUR
        lda     RAW+1
        bne     OS1             ; past the field: its entries skipped
        lda     RAW+0
        cmp     #FW
        bcc     OS2
OS1:    lda     #FW
OS2:    sta     TCOL
        clc
        adc     RAW+2
        sta     TEND
        lda     #0
        sta     TROW
        lda     PFL
        ora     #PL_SET
        sta     PFL
        jmp     PL1

; TALK seat, len, text: the phrase in the HUD's first row (12 characters)
; TALK seat, len, text: "NAME: text" copied after the names in PB_NAMES
; (TKBASE on), a window of it a pass (TKC: 1 + the text's bytes in so far;
; the op runs again until all is in), then ui.asm's TALKTK scrolls it across
; the HUD's first row (TKN: its clock). With the names store not whole: the
; first 12 characters, as they were.
OPTALK: lda     #2
        jsr     ARGS            ; (PPC: the text)
        lda     TKC
        beq     OTK0
        jmp     OTK5
OTK0:   lda     #0              ; (the last phrase stops: its text goes)
        sta     TKN
        lda     SNDE            ; (a blip, unless a sound plays)
        bne     OTK1
        lda     #SFX_UI_TALK
        sta     SNDE
OTK1:   lda     #PB_NAMES
        sta     FNRSEL+FH_PATHO
        lda     FNPLNH
        bne     OTKOLDJ
        lda     FNPLNL          ; the names store whole: back to its end
        sec
        sbc     #TKBASE
        bcs     OTK1B
OTKOLDJ: jmp    OTKOLD
OTK1B:
        tax
        beq     OTK2
        lda     #FP_POPCH
OTK1A:  sta     FNRSEL+FH_PATHO
        dex
        bne     OTK1A
OTK2:   lda     #WINB           ; the name, into the window
        sta     CBD
        lda     #0
        sta     CBD+1
        lda     #8
        sta     CBC
        lda     #$FF            ; (the window holds no script now)
        sta     TWIN
        lda     RAW+0
        and     #15
        asl     a
        asl     a
        asl     a
        ldx     #0
        ldy     #FB_PPOKE
        jsr     FBLIT
        lda     #PB_NAMES
        sta     FNRSEL+FH_PATHO
        ldx     #0
        stx     PN              ; (past its last letter: spaces trimmed)
OTK3:   lda     WIN,x           ; its letters (a NUL ends it), then ": "
        beq     OTK4
        sta     FNRSEL+FH_PATHC
        inx
        cmp     #' '
        beq     OTK3A
        stx     PN
OTK3A:  cpx     #8
        bne     OTK3
OTK4:   cpx     PN              ; (trailing spaces back off)
        beq     OTK4A
        lda     #FP_POPCH
        sta     FNRSEL+FH_PATHO
        dex
        bne     OTK4
OTK4A:  lda     #':'
        sta     FNRSEL+FH_PATHC
        lda     #' '
        sta     FNRSEL+FH_PATHC
        lda     PN
        clc
        adc     #2
        ldx     #TKLB&$FF
        jsr     TKPOKE
        lda     #1
        jmp     OTK9            ; (TKC 1: the text next pass)
OTK5:   sec                     ; a window of the text: from PPC + TKC - 1
        sbc     #1
        sta     PAI
        lda     PPC
        pha
        clc
        adc     PAI
        sta     PPC
        jsr     WINAT
        pla
        sta     PPC
        lda     #PB_NAMES
        sta     FNRSEL+FH_PATHO
        lda     RAW+1           ; n = the rest of it, at most WINLEN
        sec
        sbc     PAI
        cmp     #WINLEN
        bcc     OTK6
        lda     #WINLEN
OTK6:   sta     PN
        ldx     #0
OTK7:   lda     WIN,x
        sta     FNRSEL+FH_PATHC
        inx
        cpx     PN
        bne     OTK7
        lda     TKL             ; the length so far
        clc
        adc     PN
        ldx     #TKLB&$FF
        jsr     TKPOKE
        lda     PAI
        clc
        adc     PN
        cmp     RAW+1
        bcs     OTK8
        adc     #1              ; (more: TKC on)
OTK9:   ldx     #TKCB&$FF
        jsr     TKPOKE
        lda     PPC             ; the op again, next pass
        sec
        sbc     #3
        sta     PPC
        rts
OTK8:   lda     #0              ; all in: the clock starts (ui.asm)
        ldx     #TKCB&$FF
        jsr     TKPOKE
        lda     #TKSTART
        sta     TKN
        lda     RAW+1
        jmp     SKIP
OTKOLD: lda     #0              ; (the store not whole: 12 as they are)
        ldx     #TKLB&$FF
        jsr     TKPOKE
        lda     #PB_SCRIPT
        sta     FNRSEL+FH_PATHO
        lda     #HUDROW
        sta     CBD
        lda     #0
        sta     CBD+1
        lda     RAW+1
        cmp     #FNTCOL
        bcc     OTKO1
        lda     #FNTCOL
OTKO1:  sta     CBC
        lda     PPC
        ldx     #0
        ldy     #FB_PATH
        jsr     FBLIT
        lda     #TALKT
        sta     TKN
        lda     RAW+1
        jmp     SKIP
; TKPOKE -- the talk's cell X (plane 0) = A
TKPOKE: stx     CBD
        ldx     #0
        stx     CBD+1
        ldy     #FB_POKE
        jmp     FBLIT

; SOUND id, size: its effect now (a boom by its size)
OPSND:  lda     #2
        jsr     ARGS
        ldx     RAW+0
        cpx     #16             ; (SND_* 0-15)
        bcs     OSN9
        lda     PSFX,x
        cpx     #SND_BOOM
        bne     OSN1
        lda     RAW+1
        and     #3
        tax
        lda     PBOOM,x
OSN1:   sta     SNDE
OSN9:   jmp     PL1

; DAMAGE seat, amount, energy left
OPDMG:  lda     #3
        jsr     ARGS
        ldx     RAW+0
        cpx     #10
        bcs     PL1K
        txa
        clc
        adc     #TENB&$FF
        sta     CBD
        lda     #TENB>>8
        sta     CBD+1
        lda     RAW+2
        jsr     POKE
        lda     RAW+0
        cmp     TURN
        bne     PL1K
        lda     TKN             ; (the HUD again, unless a phrase is up)
        bne     PL1K
        lda     RFLAGS
        ora     #RF_HUD
        sta     RFLAGS
PL1K:   jmp     PL1

; DEATH seat, effect: gone (the shooter at once; the others' sprites and
; marks with the jobs, after the shot)
OPDTH:  lda     #2
        jsr     ARGS
        ldx     RAW+0
        cpx     #10
        bcs     PL1K
        txa
        clc
        adc     #TXB&$FF
        sta     CBD
        lda     #TXB>>8
        sta     CBD+1
        lda     TX,x
        and     #(~TX_ALIVE)&$FF
        jsr     POKE
        lda     RFLAGS
        ora     #RF_JOBS
        sta     RFLAGS
        jmp     PL1

; FIRE seat, angle, power16, weapon: the barrel and the HUD's weapon
OPFIRE: lda     #5
        jsr     ARGS
        ldx     RAW+0
        cpx     #10
        bcs     PL1K
        txa
        clc
        adc     #TAB&$FF
        sta     CBD
        lda     #TAB>>8
        sta     CBD+1
        lda     RAW+1
        jsr     POKE
        lda     #SWPNB&$FF
        sta     CBD
        lda     #SWPNB>>8
        sta     CBD+1
        lda     RAW+4
        jsr     POKE
        lda     RFLAGS
        ora     #RF_HUD
        sta     RFLAGS
        jmp     PL1

; FLASH colour, frames: the sky
OPFLSH: lda     #2
        jsr     ARGS
        lda     #$0E
        sta     FLC
        lda     RAW+1
        bne     OF1
        lda     #1
OF1:    sta     FLN
        jmp     PL1

; ---------------------------------------------------------------- frames
; ANIM -- one frame's movement: the tracks step, the timers count.
ANIM:   ldx     #0
        ldy     #0
        jsr     TSTEP
        ldx     #TRKSZ
        ldy     #T1AX-T0AX
        jsr     TSTEP
        lda     FBN
        beq     AN1
        dec     FBN
AN1:    lda     FLN
        beq     AN2
        dec     FLN
AN2:    rts                     ; (the talk's clock: ui.asm's TALKTK)
; TSTEP -- the track at X (its AX/AY at T0AX + Y): X += VX, Y += VY,
; VX += AX, VY += AY (24-bit); off after its last step's frame.
TSTEP:  lda     T0N,x
        beq     TS9
        cmp     #1
        bne     TS1
        lda     #0
        sta     T0N,x
TS9:    rts
TS1:    dec     T0N,x
        clc
        lda     T0X,x
        adc     T0VX,x
        sta     T0X,x
        lda     T0X+1,x
        adc     T0VX+1,x
        sta     T0X+1,x
        lda     T0X+2,x
        adc     T0VX+2,x
        sta     T0X+2,x
        clc
        lda     T0Y,x
        adc     T0VY,x
        sta     T0Y,x
        lda     T0Y+1,x
        adc     T0VY+1,x
        sta     T0Y+1,x
        lda     T0Y+2,x
        adc     T0VY+2,x
        sta     T0Y+2,x
        lda     T0AX+1,y
        and     #$80
        beq     TS2
        lda     #$FF
TS2:    sta     MTMP
        clc
        lda     T0VX,x
        adc     T0AX,y
        sta     T0VX,x
        lda     T0VX+1,x
        adc     T0AX+1,y
        sta     T0VX+1,x
        lda     T0VX+2,x
        adc     MTMP
        sta     T0VX+2,x
        lda     T0AX+3,y
        and     #$80
        beq     TS3
        lda     #$FF
TS3:    sta     MTMP
        clc
        lda     T0VY,x
        adc     T0AX+2,y
        sta     T0VY,x
        lda     T0VY+1,x
        adc     T0AX+3,y
        sta     T0VY+1,x
        lda     T0VY+2,x
        adc     MTMP
        sta     T0VY+2,x
        rts

; ---------------------------------------------------------------- bytes
; GETP -- the script's byte at PPC (and PPC moves on), through the plane
; window (shared with the terrain bank's PEEKB: TWIN, PB_SCRIPT). A, X, Y,
; MTMP spent.
GETP:   lda     TWIN
        cmp     #WINMAX+1
        bcs     GP2
        lda     PPC
        cmp     TWIN
        bcc     GP2
        sbc     TWIN
        cmp     #WINLEN
        bcs     GP2
GP1:    tax
        lda     WIN,x
        inc     PPC
        rts
GP2:    lda     TBUF
        sta     FNRSEL+FH_PATHO
        lda     #WINB
        sta     CBD
        lda     #0
        sta     CBD+1
        lda     #WINLEN
        sta     CBC
        lda     PPC
        cmp     #WINMAX+1
        bcc     GP3
        lda     #WINMAX
GP3:    sta     TWIN
        ldx     #0
        ldy     #FB_PPOKE
        jsr     FBLIT
        lda     PPC
        sec
        sbc     TWIN
        jmp     GP1
; WINAT -- the window refilled at PPC (TWIN = PPC: a segment's op never
; starts past WINMAX with 16 bytes after it)
WINAT:  lda     TBUF
        sta     FNRSEL+FH_PATHO
        lda     #WINB
        sta     CBD
        lda     #0
        sta     CBD+1
        lda     #WINLEN
        sta     CBC
        lda     PPC
        sta     TWIN
        ldx     #0
        ldy     #FB_PPOKE
        jmp     FBLIT
; ARGS -- A bytes of the script into RAW
ARGS:   sta     PN
        ldy     #0
AG1:    sty     PAI
        jsr     GETP
        ldy     PAI
        sta     RAW,y
        iny
        cpy     PN
        bne     AG1
        rts
; POKE -- plane byte CBD = A
POKE:   ldx     #0
        ldy     #FB_POKE
        jmp     FBLIT

; ---------------------------------------------------------------- segments
; PSTARTQ -- a whole segment starts if this hop has the time for it
PSTARTQ: lda    LF2
        and     #LF_PNEW
        beq     PQ9
        lda     FNACKS          ; (the cart idle: PREST's blits)
        cmp     FNSEQ
        bne     PQ9
        lda     #PSCOST
        jsr     TIMEOK
        bcc     PQ9
        jmp     PSTART
PQ9:    rts
; PSTART -- a whole segment: once the field is in (no G columns waiting, no
; load), its cells set (a new shot: nothing moving; a later segment: as the
; last one left them), and it plays. Off the field it is acked unplayed.
PSTART: lda     TCOL
        cmp     TEND
        bcc     PS9
        lda     RFLAGS
        and     #RF_LOAD
        bne     PS9
        lda     LF2
        and     #(~LF_PNEW)&$FF
        sta     LF2
        lda     RLEFT           ; reply bytes after the segment (none should
        beq     PS0             ;   be: the server holds) go with the
        clc                     ;   decoder's cells: counted all the same
        adc     LCRED           ;   (CAP_EXACT: the server's count is ours),
        sta     LCRED           ;   and the whole state asked for again
        lda     LFLAGS
        ora     #LF_RESYNC
        sta     LFLAGS
        lda     #0
        sta     RLEFT
PS0:    lda     MSCR
        cmp     #SN_FIELD
        beq     PS1
        jmp     PACK
PS1:    lda     DSEG
        beq     PS2
        lda     LF2
        and     #LF_SAVED
        beq     PS2
        jsr     PREST
        jmp     PS3
PS2:    lda     #0
        ldx     #PSAVEN-1
PS2A:   sta     ZPLAY,x
        dex
        bpl     PS2A
PS3:    lda     #0
        sta     PPC
        sta     PBEH
        sta     PFL
        lda     #1
        sta     PWAIT
        lda     #PB_SCRIPT
        sta     TBUF
        lda     #$FF
        sta     TWIN
        lda     LF2
        and     #(~LF_SAVED)&$FF
        ora     #LF_PLAY
        sta     LF2
PS9:    rts
; PACK -- the segment is done with: the decoder's cells again (between
; frames, the reply read), the link goes on, D.
PACK:   lda     #0
        sta     RLEFT
        sta     DST
        lda     LF2
        ora     #LF_DONE
        sta     LF2
        lda     LFLAGS
        and     #(~LF_HOLD)&$FF
        sta     LFLAGS
        rts
; PSAVE / PREST -- the cells a later segment needs (ZPLAY+0..PSAVEN-1:
; the clock's cells too, which PSTART sets again), into PB_SAVE and back
PSAVE:  lda     #PB_SAVE
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        ldx     #0
PV1:    lda     ZPLAY,x
        sta     FNRSEL+FH_PATHC
        inx
        cpx     #PSAVEN
        bne     PV1
        lda     LF2
        ora     #LF_SAVED
        sta     LF2
        rts
PREST:  lda     #0
        jsr     PRWIN
        ldx     #WINLEN-1
PR1:    lda     WIN,x
        sta     ZPLAY,x
        dex
        bpl     PR1
        lda     #WINLEN
        jsr     PRWIN
        ldx     #WINLEN-1
PR2:    lda     WIN,x
        sta     ZPLAY+WINLEN,x
        dex
        bpl     PR2
        lda     #WINLEN*2
        jsr     PRWIN
        ldx     #PSAVEN-WINLEN*2-1
PR3:    lda     WIN,x
        sta     ZPLAY+WINLEN*2,x
        dex
        bpl     PR3
        lda     #$FF            ; (the window holds PB_SAVE's bytes)
        sta     TWIN
        rts
; PRWIN -- PB_SAVE's bytes A.. into the window
PRWIN:  pha
        lda     #PB_SAVE
        sta     FNRSEL+FH_PATHO
        lda     #WINB
        sta     CBD
        lda     #0
        sta     CBD+1
        lda     #WINLEN
        sta     CBC
        pla
        ldx     #0
        ldy     #FB_PPOKE
        jmp     FBLIT

        INCLUDE "blit.inc"

DSTART:
TOFF:   db      0,TRKSZ
AXBL:   db      T0AB&$FF,T1AB&$FF
        INCLUDE "sfxtab.inc"
AXBH:   db      T0AB>>8,T1AB>>8
OPN     EQU     $3B
OPL:
        db      OPEND&$FF,OPWAIT&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF
        db      OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF
        db      OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF,OPARC&$FF,OPPATH&$FF
        db      OPSTOP&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF
        db      OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF
        db      OPEND&$FF,OPEND&$FF,OPEXP&$FF,OPSK7&$FF,OPEND&$FF,OPSK10&$FF
        db      OPFLOW&$FF,OPSET&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF
        db      OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF,OPEND&$FF
        db      OPTALK&$FF,OPSND&$FF,OPSK3&$FF,OPDMG&$FF,OPSK6&$FF,OPDTH&$FF
        db      OPSK5&$FF,OPSK2&$FF,OPSK1&$FF,OPFLSH&$FF,OPFIRE&$FF
OPH:
        db      OPEND>>8,OPWAIT>>8,OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8
        db      OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8
        db      OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8,OPARC>>8,OPPATH>>8
        db      OPSTOP>>8,OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8
        db      OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8
        db      OPEND>>8,OPEND>>8,OPEXP>>8,OPSK7>>8,OPEND>>8,OPSK10>>8
        db      OPFLOW>>8,OPSET>>8,OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8
        db      OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8,OPEND>>8
        db      OPTALK>>8,OPSND>>8,OPSK3>>8,OPDMG>>8,OPSK6>>8,OPDTH>>8
        db      OPSK5>>8,OPSK2>>8,OPSK1>>8,OPFLSH>>8,OPFIRE>>8
        END
