; field.asm -- bank 1: the field kernel, its frame and the HUD rows.
;
; One frame:
;   VSYNC -> vblank (the scene step, then the objects positioned: player 0
;   the shooter, player 1 the list's first job, the two shells) -> the field
;   (80 rows of 2 lines: build/a26/kernel.inc, tools/a26/mkfield.py) -> the
;   HUD's three text rows -> overscan
;
; Kernel register contract: Y = the row, A = its PF0L (preloaded), X = player
; 1's graphics for it, S = ENAM1 (the shells' `php`). No JSR inside.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "../../build/a26/tail.inc"

        ORG     $1000
FENTRY: lda     MENT
        cmp     #ENENTER
        bne     FRAME
; ---- a new field: the first frame is blank while the registers are set
        jsr     FSTART
FE1:    bit     TIMINT
        bpl     FE1
        sta     WSYNC
        lda     #VITIM
        sta     TIM64T
FE2:    bit     TIMINT
        bpl     FE2
        sta     WSYNC
        lda     #OSTIM
        sta     TIM64T
        jmp     OSCAN

; ---------------------------------------------------------------- a frame
FRAME:  jsr     FSTART
        jsr     SCENE           ; the spike's scene step (the game's vblank hop)
        jsr     FSETUP          ; the objects and the kernel's cells
FVB:    bit     TIMINT
        bpl     FVB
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
        ldx     MTMP2           ; (FSETUP: player 1's row 0)
        ldy     #0
        lda     MT0
        jmp     ROW

        INCLUDE "../../build/a26/kernel.inc"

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
        sta     WSYNC
        lda     #2
        sta     VBLANK
        lda     #OSTIM
        sta     TIM64T
OSCAN:
OS1:    bit     TIMINT
        bpl     OS1
        jmp     FRAME

TOPPAD  EQU     4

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

; ---------------------------------------------------------------- set-up
; The objects for this frame and the kernel's cells. Five lines.
FSETUP: lda     #0
        sta     CTRLPF
        sta     REFP1
        sta     VDELP1
        sta     GRP0
        sta     GRP1
        lda     #$10            ; missile 0 two clocks wide, player 0 single
        sta     NUSIZ0
        lda     #$15            ; missile 1 two clocks, player 1 double width
        sta     NUSIZ1
        lda     #1
        sta     VDELP0
        lda     #C_SKY
        sta     COLUBK
        lda     #C_DIRT
        sta     COLUPF
        lda     #C_P0
        sta     COLUP0
        lda     P0REF
        sta     REFP0
; this frame's list of player 1 jobs: even frames from 0 (its graphics in
; plane 0's low nibble), odd frames from JLIST (plane 3's)
        lda     MFRAME
        and     #1
        tax                     ; 0 / 1: the parity
        beq     FS1
        lda     MT3
        ldy     #JLIST
        bne     FS2
FS1:    lda     MT0
        ldy     #0
FS2:    and     #$0F
        sta     MTMP2           ; player 1's row 0 (the kernel's X)
        lda     NPLO,x
        sta     NPTR
        lda     NPHI,x
        sta     NPTR+1
        lda     SCOL,y          ; job 0: its colour now, its place below
        sta     COLUP1
        lda     JX0,x
        sta     MTMP
        iny
        sty     JOBI
        lda     SROW,y
        sta     NEXTEV
        lda     SVL,y
        sta     VARPTR
        lda     SVH,y
        sta     VARPTR+1
        lda     SHM,y
        pha                     ; HMP1 for the first seam, after the HMOVE
; player 0: the padded shape - its top + 1 (VDELP0 shows a row late)
        ldx     P0SH
        sec
        lda     P0SL,x
        sbc     P0TOP
        sta     P0PTR
        lda     P0SHI,x
        sbc     #0
        sta     P0PTR+1
        inc     P0PTR
        bne     FS4
        inc     P0PTR+1
FS4:
; the objects: five lines (POSOBJ is one each), then the HMOVE
        lda     P0X
        ldx     #0
        jsr     POSAT
        lda     MTMP
        ldx     #1
        jsr     POSAT
        lda     M0X
        ldx     #2
        jsr     POSAT
        lda     M1X
        ldx     #3
        jsr     POSAT
        sta     WSYNC
        sta     HMOVE
        ldx     #8              ; HMxx stay put for 24 cycles after an HMOVE
FS5:    dex
        bne     FS5
        lda     #$80            ; every late HMOVE (the seams) leaves these be
        sta     HMP0
        sta     HMM0
        sta     HMM1
        sta     HMBL
        pla
        sta     HMP1
        rts

; POSAT -- object X to colour clock A. POSOBJ lands an object right of its
; argument by an amount that depends on the object (measured in MAME and
; Stella alike, tools/a26/calobj.py: P0 3, the double-width P1 12, the
; missiles 2): take it off first, wrapping.
POSAT:  sec
        sbc     POSOFF,x
        bcs     PA1
        adc     #160
PA1:    jmp     POSOBJ

; ---------------------------------------------------------------- the spike
; The scene: the shells walk down the field and across.
SCENE:
        IFDEF   SHELLX
        lda     #SHELLX         ; (calibration) the shells still, rows 70 and 74
        sta     M0X
        sta     M1X
        lda     #70
        sta     S0Y
        lda     #74
        sta     S1Y
        rts
        ENDIF
        lda     MFRAME
        lsr     a
        and     #$7F
        cmp     #FROWS
        bcc     SC1
        lda     #$FF
SC1:    sta     S0Y
        lda     MFRAME
        and     #$3F
        clc
        adc     #8
        sta     S1Y
        lda     MFRAME
        cmp     #156
        bcc     SC2
        sbc     #156
SC2:    sta     M0X
        lda     #100
        sta     M1X
        rts

        INCLUDE "textkern.inc"

DSTART:
POSOFF: db      3,12,2,2
NPLO:   db      (MT0+1)&$FF,(MT3+1)&$FF
NPHI:   db      (MT0+1)>>8,(MT3+1)>>8
        INCLUDE "../../build/a26/p0shape.inc"
        END
