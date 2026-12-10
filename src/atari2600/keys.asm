; keys.asm -- bank 13: the name keyboard (SN_NAME: no name from the lobby),
; M.U.L.E.'s A-Z 0-9 keyboard as FujiBlast has it, on the 36-column kernel.
; The stick moves the cursor (MSEL) over the 36 keys, OK and DEL; the button
; types the key, deletes one, or (OK, with at least two letters) is done: MSEL
; KDONE, which the play bank's director turns into WHDONE.
;
; Two hops a frame, as the settings': the overscan's (the input; this bank
; keeps INPREV) and the vblank's (the rows the moves left due in MSHOW, one a
; frame: a row is most of the vblank). The name is in the planes (NAMEP), as
; the HELLO sends it: POKEs.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"
        INCLUDE "coldefs.inc"
        INCLUDE "scrpos.inc"
        INCLUDE "snddefs.inc"

KGRIDW  EQU     12              ; keys a grid row
KOK     EQU     36              ; the cursor on OK, on DEL
KDEL    EQU     37
KR_NAME EQU     $10             ; MSHOW: the name's row due; bits 0-3 the key rows'
PARTT   EQU     20              ; ticks a row takes (and the trip home)
KLEN    EQU     POOL+20         ; the name's length
KT      EQU     POOL+21         ; the keys pressed this frame
KROLD   EQU     POOL+22         ; the cursor's row before
KRW     EQU     POOL+23         ; the key row being drawn
KRR     EQU     POOL+24         ; its screen row

        ORG     $1000
KENTRY: lda     MENT
        cmp     #ENVB
        bne     KE0
        jsr     KNEW            ; the vblank's: a row, then back (MRET)
        lda     #PARTT          ; (the link's transaction done first)
        jsr     TXWAIT
        bcs     KE9
        jsr     KVBL
KE9:    lda     MRET
        and     #$0F
        sta     MENT
        lda     MRET
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        jmp     MGOTO
KE0:    jsr     KNEW            ; the overscan's: the input, then on
        jsr     KEYS
        lda     INCUR
        sta     INPREV
        lda     #ENWORK
        sta     MENT
        INCLUDE "next.inc"

; KNEW -- a new screen (MSHOW $FF: the screens bank's SETUP): the cursor on
; A, every row due
KNEW:   lda     MSHOW
        cmp     #$FF
        bne     KW9
        lda     #0
        sta     MSEL
        lda     #KR_NAME|$0F
        sta     MSHOW
KW9:    rts

; ---------------------------------------------------------------- input
KEYS:   lda     MSEL
        cmp     #KDONE
        bne     KYGO
        rts
KYGO:   ldx     #0              ; the length
KY0:    lda     NAMEP,x
        beq     KY1
        inx
        cpx     #8
        bne     KY0
KY1:    stx     KLEN
        lda     INPREV          ; pressed this frame
        eor     #$FF
        and     INCUR
        sta     KT
        lda     MSEL
        jsr     KYROW
        sta     KROLD           ; the cursor's row before
        lda     KT
        lsr     a
        bcc     KY2
        lda     MSEL            ; up
        sec
        sbc     #KGRIDW
        bcc     KY9
        bcs     KYMV
KY2:    lsr     a
        bcc     KY3
        lda     MSEL            ; down (from the bottom row: OK)
        cmp     #KOK
        bcs     KY9
        adc     #KGRIDW
        cmp     #KOK
        bcc     KYMV
        lda     #KOK
        bne     KYMV
KY3:    lsr     a
        bcc     KY4
        lda     MSEL            ; left
        beq     KY9
        sec
        sbc     #1
        bcs     KYMV
KY4:    lsr     a
        bcc     KY5
        lda     MSEL            ; right
        cmp     #KDEL
        bcs     KY9
        adc     #1
        bne     KYMV
KY5:    lsr     a
        bcc     KY9
        ldx     KLEN            ; the button
        lda     MSEL
        cmp     #KOK
        bne     KY6
        cpx     #2
        bcc     KY9
        lda     #KDONE          ; done: the director's
        sta     MSEL
        rts
KY6:    cmp     #KDEL
        bne     KY7
        txa
        beq     KY9
        dex
        lda     #0
        beq     KYPK
KY7:    cpx     #8
        bcs     KY9
        tay
        lda     KCHARS,y
KYPK:   jsr     NPOKE
        lda     MSHOW
        ora     #KR_NAME
        sta     MSHOW
KYTK:   lda     #SFX_UI_TICK    ; (a tick, unless something plays)
        ldx     SNDE
        bne     KY9
        sta     SNDE
KY9:    rts
KYMV:   sta     MSEL            ; moved: its row now, and the one it left
        jsr     KYROW
        tax
        lda     KRBIT,x
        ldx     KROLD
        ora     KRBIT,x
        ora     MSHOW
        sta     MSHOW
        jmp     KYTK
; KYROW -- A = key A's row: 0-2 the grid, 3 OK and DEL.
KYROW:  ldx     #0
KYR1:   cmp     #KGRIDW
        bcc     KYR2
        sbc     #KGRIDW
        inx
        cpx     #3
        bne     KYR1
KYR2:   txa
        rts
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

; ---------------------------------------------------------------- rows
; KVBL -- the rows KEYS marked in MSHOW, one a frame.
KVBL:   lda     MSEL
        cmp     #KDONE
        beq     KV9
        lda     MSHOW
        and     #KR_NAME
        beq     KV1
        jsr     KNAME
        bcs     KV9
        lda     #(~KR_NAME)&$FF
        and     MSHOW
        sta     MSHOW
        rts
KV1:    ldx     #0
KV2:    lda     MSHOW
        and     KRBIT,x
        bne     KV3
        inx
        cpx     #4
        bne     KV2
KV9:    rts
KV3:    stx     KRW
        jsr     KROW
        bcs     KV9
        ldx     KRW
        lda     KRBIT,x
        eor     #$FF
        and     MSHOW
        sta     MSHOW
        rts

; KNAME -- the name so far, a '-' a letter still to come.
KNAME:  lda     #KNAMER
        jsr     FNROWA
        lda     #KNAMEC
        jsr     FNSPC
        ldx     #0
KN1:    lda     NAMEP,x
        bne     KN2
        lda     #'-'
KN2:    sta     FNRSEL+FH_TCHR
        inx
        cpx     #8
        bne     KN1
        lda     #C_NAME
        jmp     VENDR

; KROW -- key row KRW (0-2 the grid, 3 OK and DEL): its keys, the cursor's
; in brackets, and the row lit when the cursor is on it. Carry clear: drawn.
KROW:   lda     MSEL
        jsr     KYROW           ; the cursor's row
        ldy     #0              ; (black)
        cmp     KRW
        bne     KR1
        ldy     #C_KEY
KR1:    lda     KRW
        asl     a
        adc     #KROWR0
        sta     KRR
        sta     CBD             ; its background
        lda     #0
        sta     CBD+1
        sty     CBC
        tax
        ldy     #FB_K36BG
        jsr     TBLIT
        bcs     KR9
        lda     KRR
        jsr     FNROWA
        lda     KRW
        cmp     #3
        beq     KROK
        asl     a               ; the row's first key: row * 12
        asl     a
        sta     MTMP
        asl     a
        adc     MTMP
        tax
        ldy     #KGRIDW
KR2:    jsr     KOPEN
        lda     KCHARS,x
        sta     FNRSEL+FH_TCHR
        jsr     KSHUT
        inx
        dey
        bne     KR2
        lda     #C_KEYS
        jmp     VENDR
KROK:   lda     #12
        jsr     FNSPC
        ldx     #KOK
        jsr     KOPEN
        lda     #'O'
        sta     FNRSEL+FH_TCHR
        lda     #'K'
        sta     FNRSEL+FH_TCHR
        jsr     KSHUT
        lda     #4
        jsr     FNSPC
        ldx     #KDEL
        jsr     KOPEN
        lda     #'D'
        sta     FNRSEL+FH_TCHR
        lda     #'E'
        sta     FNRSEL+FH_TCHR
        lda     #'L'
        sta     FNRSEL+FH_TCHR
        jsr     KSHUT
        lda     #C_KEYS
        jmp     VENDR
KR9:    rts

; KOPEN / KSHUT -- '[' / ']' if key X is the cursor's, else ' '. Keep X, Y.
KOPEN:  lda     #'['
        bne     KSH1
KSHUT:  lda     #']'
KSH1:   cpx     MSEL
        beq     KSH2
        lda     #' '
KSH2:   sta     FNRSEL+FH_TCHR
        rts


        INCLUDE "blit.inc"
        INCLUDE "vbwait.inc"

DSTART:
KRBIT:  DB      1,2,4,8
KCHARS: DB      "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        END
