; field.asm -- bank 1: the field kernel, its frame and the HUD rows.
;
; One frame:
;   VSYNC -> the vblank's hop (the terrain bank: player 1's jobs when the
;   tanks change, terrain units while there is time, then the objects
;   positioned and the kernel's cells: FSETUP) -> the field (80 rows of 2
;   lines: kernel.inc, tools/a26/mkfield.py) -> the HUD's three text rows ->
;   the overscan's hops (PLAY, NET, DEC), which hand back here
;
; While the field loads (RF_LOAD: on entering it, until the whole state and
; terrain are in) the picture is blank: the frames stay 262 lines and the
; decoder and the terrain units have the picture's time too.
;
; Kernel register contract: Y = the row, A = its PF0L (preloaded), X = player
; 1's graphics for it, S = ENAM1 (the shells' `php`). No JSR inside.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "proto.inc"

        ORG     $1000
FENTRY: lda     MENT
        cmp     #ENVB
        beq     FVB
        cmp     #ENBLANK
        bne     FEN1
        jmp     FBLK1
FEN1:   cmp     #ENLINK
        beq     FLINK
        cmp     #ENENTER
        bne     FFRAME
; ---- a new field: its planes cleared, then blank frames until it is in
        jsr     FSTART
        jsr     FCLEAR
        lda     RFLAGS
        ora     #RF_LOAD|RF_JOBS|RF_HUD
        sta     RFLAGS
        lda     #$FF
        sta     TV
FE1:    bit     TIMINT          ; (a blank picture, then the overscan's hops)
        bpl     FE1
        sta     WSYNC
        lda     #VITIM          ; (the picture's time, blank)
        sta     TIM64T
        jmp     FBLK1

; ---- a blank picture for the link (a WRITE too big for an overscan)
FLINK:  jsr     FSTART
FL1:    bit     TIMINT
        bpl     FL1
        sta     WSYNC
        lda     #VITIM          ; (VBLANK stays on)
        sta     TIM64T
        lda     #(BKFIELD<<4)|ENBLANK
        sta     MRET
        lda     #ENWORK
        sta     MENT
        lda     #BKNET
        jmp     MGOTO

; ---------------------------------------------------------------- a frame
FFRAME: jsr     FSTART
        lda     #(BKFIELD<<4)|ENVB ; the vblank's hop, back to FVB (a segment
        sta     MRET            ;   playing: the player's first, then the
        lda     #ENVB           ;   terrain bank's)
        sta     MENT
        lda     LF2
        and     #LF_PLAY
        beq     FF1
        lda     #BKPLYR
        jmp     MGOTO
FF1:    lda     #ENJOBS
        sta     MENT
        lda     #BKTERR
        jmp     MGOTO
FVB:    lda     RFLAGS          ; loading, or the jobs again: a blank picture
        and     #RF_LOAD        ;   (a shot leaves the jobs for after it: the
        bne     FVBB            ;   tanks that die or fall wait for the state;
        lda     LF2             ;   but their second half follows the first
        bmi     FVBB            ;   at once: LF_JOBS2, bit 7)
        lda     RFLAGS
        and     #RF_JOBS
        beq     FVB1
        lda     PHASE
        cmp     #PH_SHOT
        beq     FVB1
FVBB:   jmp     FBLK
FVB1:   bit     TIMINT
        bpl     FVB1
        sta     WSYNC
        lda     #0
        sta     VBLANK
        lda     #VITIM
        sta     TIM64T
; ---- the top margin
        ldx     #TOPPAD
FTP:    sta     WSYNC
        dex
        bne     FTP
; ---- into the field: S = ENAM1, X = player 1's row 0, A = row 0's PF0L
        ldx     #ENAM1
        txs
        ldx     P1ROW0          ; (FSETUP: player 1's row 0)
        ldy     #0
        lda     MT0
        jmp     ROW

        INCLUDE "kernel.inc"

; ---- after row 79 (from its line B's event test)
FEND:   ldx     #$FF
        txs
        lda     #0
        sta     WSYNC
        sta     GRP1
        sta     GRP0
        sta     GRP1            ; (latches the delayed GRP0)
        sta     ENAM0
        sta     ENAM1
        sta     PF0
        sta     PF1
        sta     PF2
        sta     COLUBK
        jsr     TXTPOS
        lda     #C_TEXT
        sta     COLUP0
        sta     COLUP1
        ldy     #HUDROW*FNTCLH
        jsr     TINK5
        jsr     TINK5
        jsr     TINK5
FPAD:   bit     TIMINT
        bpl     FPAD
FBLK2:  sta     WSYNC
        lda     #2
        sta     VBLANK
        lda     #OSTIM
        sta     TIM64T
; ---- the overscan's hops: PLAY, NET, DEC, back to the next frame
        lda     #(BKFIELD<<4)|ENFRAME
        sta     MRET
        lda     #ENWORK
        sta     MENT
        lda     #BKPLAY
        jmp     MGOTO
; ---- a blank picture (loading, or the jobs again): its time for the jobs
; bank and the terrain bank (ENLOAD), which hand back to ENBLANK
FBLK:   bit     TIMINT
        bpl     FBLK
        sta     WSYNC
        lda     #VITIM          ; (VBLANK stays on)
        sta     TIM64T
        lda     #(BKFIELD<<4)|ENBLANK
        sta     MRET
        lda     #ENLOAD
        sta     MENT
        lda     #BKJOBS         ; (the jobs, then the terrain's passes)
        jmp     MGOTO
FBLK1:  bit     TIMINT
        bpl     FBLK1
        jmp     FBLK2

TOPPAD  EQU     6

; ---------------------------------------------------------------- VSYNC
FSTART: bit     TIMINT
        bpl     FSTART
        sta     WSYNC
        lda     #2
        sta     VSYNC
        sta     WSYNC
        sta     WSYNC
        sta     WSYNC
        lda     #0
        sta     VSYNC
        lda     #2
        sta     VBLANK
        lda     #VBTIM
        sta     TIM64T
        inc     MFRAME
        rts

; FCLEAR -- the field's rows (plane bytes 0-79, all six) and the HUD's rows
; to nothing: a text screen left its rows there.
FCLEAR: lda     #PB_STAGE
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        ldx     #FROWS
        lda     #0
FC1:    sta     FNRSEL+FH_PATHC
        dex
        bne     FC1
        lda     #5
        sta     MTMP2
FC2:    lda     MTMP2           ; plane * 128
        lsr     a
        sta     CBD+1
        lda     #0
        ror     a
        sta     CBD
        lda     #FROWS
        sta     CBC
        lda     #0
        tax
        ldy     #FB_PPOKE
        jsr     FBLIT
        dec     MTMP2
        bpl     FC2
        ldx     #HUDROW         ; the HUD's rows: blank
FC3:    txa
        jsr     FNROWA
        lda     #0
        sta     FNRSEL+FH_TEND
        inx
        cpx     #HUDROW+3
        bne     FC3
        rts

        INCLUDE "blit.inc"
        INCLUDE "textkern.inc"

DSTART:
        INCLUDE "p0shape.inc"
        END
