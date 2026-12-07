; screens.asm -- bank 5: the text screens (title, name wheel, room list,
; connecting, waiting room, link lost, shop, results). A display bank: it
; draws a frame, then hops to PLAY, NET and DEC, which hand back here.
;
; A screen is SNROWS rows of 12 characters the CARTRIDGE composes (TROW/
; TCHR/TEND); this bank only streams them to the players (the text kernel,
; the Battleship client's) with a colour a row. The strings are generated
; (tools/a26/mkscr.py); names and values are blitted over them as the
; decoder meets them. FujiBlast's screens bank.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "coldefs.inc"

        ORG     $1000
SENTRY: lda     MENT
        cmp     #ENBLANK
        beq     SE2
        cmp     #ENVB
        beq     SFV
        cmp     #ENLINK
        beq     SEL
        cmp     #ENENTER
        bne     SFR
; a new screen: its first frame is blank, its rows are composed while the
; picture's time goes by (every frame stays 262 lines), and the link has a
; turn there too (a WRITE too big for an overscan: the HELLO)
        jsr     SVSYNC
SE1:    bit     TIMINT
        bpl     SE1
        sta     WSYNC
        lda     #VITIM          ; (VBLANK stays on)
        sta     TIM64T
        jsr     SETUP
SEL1:   lda     #(BKSCR<<4)|ENBLANK
        sta     MRET
        lda     #ENWORK
        sta     MENT
        lda     #BKNET
        jmp     MGOTO
; a blank picture for the link (a WRITE too big for an overscan), the
; screen as it was
SEL:    jsr     SVSYNC
SEL0:   bit     TIMINT
        bpl     SEL0
        sta     WSYNC
        lda     #VITIM          ; (VBLANK stays on)
        sta     TIM64T
        jmp     SEL1
SE2:    bit     TIMINT
        bpl     SE2
        sta     WSYNC
        lda     #OSTIM
        sta     TIM64T
        jmp     SOS
; a frame: VSYNC; the shop and the results compose their rows in the
; vblank's hop (the shop bank), which hands back to SFV
SFR:    jsr     SVSYNC
        lda     #(BKSCR<<4)|ENVB
        sta     MRET
        lda     #ENVB
        sta     MENT
        ldx     #BKSET
        lda     MSCR
        cmp     #SN_SET
        beq     SFH
        ldx     #BKSHOP
        cmp     #SN_SHOP
        beq     SFH
        cmp     #SN_RESULT
        beq     SFH
        cmp     #SN_WAIT        ; the waiting room: its seats' marks
        bne     SFV
        jsr     SMARKS
        jmp     SFV
SFH:    txa
        jmp     MGOTO
SFV:    jsr     SFRAME
SOS:    lda     #(BKSCR<<4)|ENFRAME
        sta     MRET
        lda     #ENWORK
        sta     MENT
        lda     #BKPLAY
        jmp     MGOTO

; ---------------------------------------------------------------- one frame
SFRAME: lda     #0
        sta     CTRLPF
        jsr     TXTPOS
        ldx     MSCR            ; the screen's row-colour table (the frame's)
        dex
        lda     SCCL,x
        sta     MTABL
        lda     SCCH,x
        sta     MTABL+1
DVBLP:  bit     TIMINT
        bpl     DVBLP
        sta     WSYNC
        lda     #0
        sta     VBLANK
        lda     #VITIM
        sta     TIM64T
        ldx     #TOPPAD         ; centre the rows
DT1:    sta     WSYNC
        dex
        bne     DT1
        ldy     #0              ; the plane byte of the row
        lda     #0
        sta     KT0             ; the row
SRWL:   sty     KT1
        ldy     KT0
        lda     (MTABL),y       ; its colour
        bpl     SR0
        and     #15             ; a seat row: the seat's colour
        tax
        lda     SEATCOL,x
SR0:    ldx     MSCR            ; the room list, the shop, the settings: the
        cpx     #SN_ROOMS       ;   picked row in gold (the shop's: under its
        beq     SR0A            ;   top, MSHOW; the settings': its label)
        cpx     #SN_SET
        beq     SR0S
        cpx     #SN_SHOP
        bne     SR1
        tax                     ; (the row's colour)
        lda     MSEL
        sec
        sbc     MSHOW
        clc
        adc     #3
        cmp     KT0
        bne     SR0B
        ldx     #C_GOLD
SR0B:   txa
        jmp     SR1
SR0S:   tax
        lda     MSEL
        sec
        sbc     MSHOW
        asl     a
        clc
        adc     #2
        cmp     KT0
        bne     SR0B
        ldx     #C_GOLD
        bne     SR0B
SR0A:   ldx     KT0
        dex
        dex
        dex
        cpx     MSEL
        bne     SR1
        lda     #C_GOLD
SR1:    sta     COLUP0
        sta     COLUP1
        ldy     KT1
        jsr     TINK5
        inc     KT0
        lda     KT0
        cmp     #SNROWS
        beq     SPAD
        jmp     SRWL
SPAD:   bit     TIMINT
        bpl     SPAD
        sta     WSYNC
        lda     #2
        sta     VBLANK
        lda     #OSTIM
        sta     TIM64T
        rts
TOPPAD  EQU     40
; SVSYNC -- the overscan's end, VSYNC, the vblank's timer.
SVSYNC: bit     TIMINT
        bpl     SVSYNC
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

; SMARKS -- the waiting room's marks when the seats or a state came ('>'
; mine, '*' the host's): ten cells, ~26 ticks, in the vblank (not the
; overscan: with the hops after them they ran it a line long), the cart idle
SMARKT  EQU     30
SMARKS: lda     RFLAGS
        and     #RF_SEATS|RF_STATE
        beq     SMK9
        lda     #SMARKT
        jsr     TXWAIT
        bcs     SMK9
        lda     RFLAGS
        and     #(~(RF_SEATS|RF_STATE))&$FF
        sta     RFLAGS
        lda     #9
        sta     KT2
SMK1:   ldx     KT2
        lda     #' '
        cpx     MYSEAT
        bne     SMK2
        lda     #'>'
SMK2:   cpx     HOST
        bne     SMK3
        lda     #'*'
SMK3:   pha
        lda     SMROW,x
        sta     CBD
        lda     #0
        sta     CBD+1
        pla
        ldx     #0
        ldy     #FB_TCELL
        jsr     FBLIT
        dec     KT2
        bpl     SMK1
SMK9:   rts

; ---------------------------------------------------------------- setup
; SETUP -- MSCR is the new screen: its row-colour table, every row composed.
MTABL   EQU     POOL+18         ; 2: the screen's row colours (set each frame)
LSTP    EQU     POOL+20         ; the list of rows with text
STRP    EQU     POOL+22         ; the string being copied
SETUP:  lda     #2              ; (the cart idle first: a blank picture's
        jsr     TXWAIT          ;   time is plenty)
        lda     #$FF
        sta     MSHOW           ; (the value last drawn: nothing yet)
        ldx     MSCR
        dex
        lda     SCRL,x
        sta     LSTP
        lda     SCRH,x
        sta     LSTP+1
        lda     #0
        sta     KT2             ; the row being composed
SU1:    lda     KT2
        jsr     FNROWA          ; begin it (blank unless a string follows)
        ldy     #0
        lda     (LSTP),y        ; the next row with text
        cmp     KT2
        bne     SU3
        iny
        lda     (LSTP),y
        sta     STRP
        iny
        lda     (LSTP),y
        sta     STRP+1
        lda     LSTP            ; step the list on
        clc
        adc     #3
        sta     LSTP
        bcc     SU2
        inc     LSTP+1
SU2:    ldy     #0
SU2A:   lda     (STRP),y
        beq     SU3
        jsr     FNCHR
        iny
        bne     SU2A
SU3:    lda     #0
        sta     FNRSEL+FH_TEND
        jsr     TWAIT
        inc     KT2
        lda     KT2
        cmp     #SNROWS
        bne     SU1
        lda     RFLAGS          ; the screen's live cells: drawn again
        ora     #RF_SEATS|RF_STATE
        sta     RFLAGS
        rts
; TWAIT -- the cart's text render done (FNBTXG moves; bounded)
TWAIT:  ldx     #0
TW1:    lda     FNBTXG
        cmp     KT3
        bne     TW2
        dex
        bne     TW1
TW2:    sta     KT3
        rts

        INCLUDE "textkern.inc"
        INCLUDE "blit.inc"

DSTART:
SMROW:  DB      36,48,60,72,84,96,108,120,132,144     ; (text rows 3-12)
        INCLUDE "colors.inc"
        INCLUDE "scr.inc"
        END
