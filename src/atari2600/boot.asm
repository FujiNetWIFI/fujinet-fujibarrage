; boot.asm -- bank 0: the cold start. THE M0 SPIKE: the canned scene
; (tools/a26/mkscene.py) into the planes, the HUD's rows, then the field.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "../../build/a26/tail.inc"

BSTEP   EQU     ZGAME+4         ; (the spike) the terrain test's next request

        ORG     $1000
BENTRY: lda     MENT
        cmp     #ENTEST
        bne     BCOLD
        jmp     BNEXT
BCOLD:  ldx     #$80            ; RAM survives a RESET: clear what the stack
        lda     #0              ;   does not hold (we were entered with S=$FF)
BE1:    sta     0,x
        inx
        cpx     #STKLOW
        bne     BE1
        jsr     FNCHK
        beq     BE2
BEHANG: jmp     BEHANG          ; no FujiNet cartridge: nothing to show
BE2:
; the path buffers survive a RESET: empty them all, then the stage
        ldx     #FP_SEL0
BE3:    stx     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        inx
        cpx     #FP_SEL3+1
        bne     BE3
; the six planes, 128 bytes a blit
        lda     #0
        sta     BCNT            ; plane
BP1:    lda     #PB_STAGE
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        lda     BCNT
        lsr     a
        sta     BPTR+1          ; (plane * 128) >> 8
        lda     #0
        ror     a
        sta     BPTR
        clc
        lda     BPTR
        adc     #SCENEP&$FF
        sta     MTMP
        lda     BPTR+1
        adc     #SCENEP>>8
        sta     MTMP2
        ldy     #0
BP2:    lda     (MTMP),y
        sta     FNRSEL+FH_PATHC
        iny
        bpl     BP2
        lda     BPTR
        sta     CBD
        lda     BPTR+1
        sta     CBD+1
        lda     #128
        sta     CBC
        lda     #0
        tax
        ldy     #FB_PPOKE
        jsr     FBLIT
        inc     BCNT
        lda     BCNT
        cmp     #6
        bne     BP1
; the terrain test's entries into PB_TERR (TERRTEST=1 builds; else none)
        lda     #PB_TERR
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        ldx     #0
BT1:    cpx     #NTDATA
        beq     BT2
        lda     TDATA,x
        sta     FNRSEL+FH_PATHC
        inx
        bne     BT1
BT2:    lda     #0
        sta     BSTEP
; the next request to the terrain bank, which hands back to BNEXT
BNEXT:  ldx     BSTEP
        cpx     #NTREQ
        bcs     BHUD
        inc     BSTEP
        lda     TREQO,x
        sta     TCUR
        lda     TREQX,x
        sta     TCOL
        lda     TREQE,x
        sta     TEND
        lda     #PB_TERR
        sta     TBUF
        lda     #(BKBOOT<<4)|ENTEST
        sta     MRET
        lda     #ENTALL
        sta     MENT
        lda     #BKTERR
        jmp     MGOTO
; the decoder test: shot 1's S frames into PB_SCRIPT, the length and the
; first 26 bytes back through the window for the harness
BHUD:   lda     #NSFR
        beq     BH0
        lda     #PB_SCRIPT
        sta     FNRSEL+FH_PATHO
        lda     #FP_RST
        sta     FNRSEL+FH_PATHO
        lda     #SFRAMES&$FF
        sta     DPTR
        lda     #SFRAMES>>8
        sta     DPTR+1
        lda     #NSFR
        sta     BCNT
        sta     MARKT
BD1:    jsr     DFRAME
        bcc     BD2
        inc     DBAD
BD2:    dec     BCNT
        bne     BD1
        sta     MARKT+1
        lda     #WINB
        sta     CBD
        lda     #0
        sta     CBD+1
        lda     #WINLEN
        sta     CBC
        lda     #0
        tax
        ldy     #FB_PPOKE
        jsr     FBLIT
BH0:    lda     #HUDROW
        sta     BCNT
        ldx     #0
BH1:    lda     BCNT
        jsr     FNROWA
BH2:    lda     HUDTXT,x
        jsr     FNCHR
        inx
        txa
        and     #$0F
        cmp     #12
        bne     BH2
        lda     #0
        sta     FNRSEL+FH_TEND
        jsr     TWAIT
        txa
        clc
        adc     #4
        tax
        inc     BCNT
        lda     BCNT
        cmp     #HUDROW+3
        bne     BH1
; the shooter
        lda     #SCP0X
        sta     P0X
        lda     #SCP0TOP
        sta     P0TOP
        lda     #SCP0SH
        sta     P0SH
        lda     #SCP0REF
        sta     REFP0
        sta     P0REF
        lda     #ENENTER
        sta     MENT
        lda     #BKFIELD
        jmp     MGOTO

; TWAIT -- a while for the cartridge's text render (emulation: done already)
TWAIT:  ldy     #0
TW1:    dey
        bne     TW1
        rts

        INCLUDE "blit.inc"
        INCLUDE "sdec.inc"
MARKT   EQU     $2D

DSTART:
        INCLUDE "../../build/a26/scene.inc"
HUDTXT: db      "FUJIBARRAGE ",0,0,0,0
        db      "A 090 P 0500",0,0,0,0
        db      "MINI MISSILE",0,0,0,0
        END
