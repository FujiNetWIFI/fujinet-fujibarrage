; test.asm -- bank 14 (TEST builds): an offline scene, no server. A refview
; fixture (tools/a26/mkfix.py: the field, the tanks, the first shot's
; segments) is played as in a room: the field loads through the terrain
; bank, then each segment is put in PB_SCRIPT and handed to the player as
; the decoder would, and waits for its D. The link stays held (LREQ $FF).
; tools/a26sim/refcheck.lua reads the planes when XST says done.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"

; the scene's cells: the link's, which a held link never touches
XST     EQU     LARG            ; the step (XS_*)
XSEG    EQU     LARG2           ; the segment
XOFF    EQU     LASEQ           ; bytes of it copied
XPL     EQU     LCRSNT          ; where it starts in the fixture
XPH     EQU     LTMO
XFRL    EQU     LPOLL           ; frames the segments took to play
XFRH    EQU     LPING
XS_FIELD EQU    0               ; waiting for the field to be entered
XS_TERR EQU     1               ; copying the field's entries
XS_LOAD EQU     2               ; waiting for it to load
XS_SEG  EQU     3               ; copying a segment
XS_PLAY EQU     4               ; waiting for its D
XS_DONE EQU     5
XCHUNK  EQU     24              ; bytes copied a hop
XCOPYT  EQU     22              ; ticks a copy and the hops after it take
XPTR    EQU     BPTR            ; (the pool: a hop's pointer)

        ORG     $1000
XENTRY: lda     MENT
        cmp     #ENCOLD
        bne     XSTEP
; ---- power-on (boot's, after the cart check): a shot on the field
        ldx     #FP_SEL0
XC1:    txa
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        inx
        cpx     #FP_SEL3+1
        bne     XC1
        lda     #$FF
        sta     LREQ            ; (the link held: no name)
        sta     MYSEAT
        sta     TV
        lda     #PH_SHOT
        sta     PHASE
        lda     #FIXSHOOT
        sta     TURN
        lda     #FIXSKY
        sta     SKY
        lda     #LF_GOT
        sta     LFLAGS
        lda     #0
        sta     LF2
        sta     XST
        ldx     #9              ; the tanks: TX (x, alive), TY, TA
XC2:    stx     XSEG
        txa
        clc
        adc     #TXB&$FF
        sta     CBD
        lda     #TXB>>8
        sta     CBD+1
        lda     FIXTX,x
        ora     #TX_ALIVE
        jsr     XPOKE
        ldx     XSEG
        txa
        clc
        adc     #TYB&$FF
        sta     CBD
        lda     #TYB>>8
        sta     CBD+1
        lda     FIXTY,x
        jsr     XPOKE
        ldx     XSEG
        txa
        clc
        adc     #TAB&$FF
        sta     CBD
        lda     #TAB>>8
        sta     CBD+1
        lda     FIXTA,x
        jsr     XPOKE
        ldx     XSEG
        dex
        bpl     XC2
        lda     #SN_CONN        ; a text screen first: the director moves to
        sta     MSCR            ;   the field (a shot's phase)
        lda     #ENENTER
        sta     MENT
        lda     #BKSCR
        jmp     MGOTO

; ---- a frame's step (from the play bank's hop), then on as it would go
XSTEP:  lda     XST
        cmp     #XS_FIELD
        bne     XS1
        lda     MSCR            ; the field entered (its planes cleared)?
        cmp     #SN_FIELD
        bne     XGOJ
        lda     RFLAGS
        and     #RF_LOAD
        beq     XGOJ
        lda     #FIXTERR&$FF
        sta     XPL
        lda     #FIXTERR>>8
        sta     XPH
        lda     #0
        sta     XOFF
        lda     #PB_TERR
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        inc     XST
        bne     XGOJ
        jmp     XGO
XGOJ:   jmp     XGO
XS1:    cmp     #XS_TERR
        bne     XS2
        lda     #PB_TERR
        ldx     #FIXNTER
        jsr     XCOPY
        bcc     XGOJ
        lda     #PB_TERR        ; all of it: a whole field, version 1
        sta     TBUF
        lda     #0
        sta     TCUR
        sta     TROW
        sta     TCOL
        lda     #$FF
        sta     TWIN
        lda     #40
        sta     TEND
        lda     #1
        sta     TV
        inc     XST
        bne     XGOJ
XS2:    cmp     #XS_LOAD
        bne     XS3
        lda     RFLAGS
        and     #RF_LOAD
        bne     XGOJ
        lda     #FIXSEG&$FF
        sta     XPL
        lda     #FIXSEG>>8
        sta     XPH
        lda     #0
        sta     XSEG
        sta     XFRL
        sta     XFRH
        jsr     XNEW
        inc     XST
        bne     XGOJ
XS3:    cmp     #XS_SEG
        bne     XS4
        ldy     XSEG
        lda     #PB_SCRIPT
        ldx     FIXSLL,y
        jsr     XCOPY
        bcc     XGO
        lda     #1              ; whole: the decoder's hand-over
        sta     DSID
        lda     XSEG
        sta     DSEG
        lda     LF2
        and     #(~LF_LSEG)&$FF
        ora     #LF_PNEW
        ldx     XSEG
        inx
        cpx     #FIXNSEG
        bne     XS3A
        ora     #LF_LSEG
XS3A:   sta     LF2
        lda     LFLAGS
        ora     #LF_HOLD
        sta     LFLAGS
        inc     XST
        bne     XGO
XS4:    cmp     #XS_PLAY
        bne     XGO
        inc     XFRL
        bne     XS4A
        inc     XFRH
XS4A:   lda     LF2
        and     #LF_DONE
        beq     XGO
        lda     LF2             ; its D: the next segment, or the end
        and     #(~LF_DONE)&$FF
        sta     LF2
        ldy     XSEG
        lda     XPL
        clc
        adc     FIXSLL,y
        sta     XPL
        lda     XPH
        adc     FIXSLH,y
        sta     XPH
        iny
        sty     XSEG
        cpy     #FIXNSEG
        bcs     XS4B
        jsr     XNEW
        dec     XST
        bne     XGO
XS4B:   lda     #XS_DONE
        sta     XST
; on as the play bank would have gone
XGO:    lda     #ENWORK
        sta     MENT
        lda     LF2
        and     #LF_PLAY|LF_PNEW
        beq     XGO1
        lda     #BKPLYR
        jmp     MGOTO
XGO1:   lda     #BKNET
        jmp     MGOTO

; XNEW -- PB_SCRIPT empty, a segment's copy from its start
XNEW:   lda     #PB_SCRIPT
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        lda     #0
        sta     XOFF
        rts
; XCOPY -- path buffer A gets the fixture's bytes XP+XOFF.. of X (0: 256),
; XCHUNK a hop (none when the overscan is short). Carry set: all are in.
XCOPY:  pha
        bit     TIMINT
        bmi     XCP0
        lda     INTIM
        cmp     #XCOPYT
        bcs     XCP00
XCP0:   pla                     ; (not this frame)
        clc
        rts
XCP00:  pla
        sta     FNRSEL+FH_PATHO
        stx     MTMP2
        lda     XPL
        sta     XPTR
        lda     XPH
        sta     XPTR+1
        ldx     #XCHUNK
        ldy     XOFF
XCP1:   lda     (XPTR),y
        sta     FNRSEL+FH_PATHC
        iny
        cpy     MTMP2
        beq     XCP2
        dex
        bne     XCP1
        sty     XOFF
        clc
        rts
XCP2:   sty     XOFF
        sec
        rts
XPOKE:  ldx     #0
        ldy     #FB_POKE
        jmp     FBLIT

        INCLUDE "blit.inc"

DSTART:
        INCLUDE "fixture.inc"
        END
