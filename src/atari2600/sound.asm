; sound.asm -- bank 12: the TIA's two voices, a frame each (a hop of the
; overscan's, after the screens' logic: next.inc), then on (route.inc).
; tools/a26/mksnd.py's tables.
        CPU     6502UNDOC
        INCLUDE "vcs.inc"
        INCLUDE "fujinet.inc"
        INCLUDE "bdefs.inc"
        INCLUDE "tail.inc"

        ORG     $1000
SNENTRY: jsr    SOUND           ; (the overscan's: after the screens' logic)
        lda     #ENWORK
        sta     MENT
        INCLUDE "route.inc"

; SOUND -- a frame of each voice (tools/a26/mksnd.py's tables): voice 0 the
; effect, a step every other frame; voice 1 the tune, a note for its frames,
; its last two silent.
TUNEV   EQU     6               ; the tune's volume (under the effects')
SOUND:  ldx     SNDE
        beq     SO2
        lda     SNDCV,x
        cmp     #$FF
        beq     SO1
        sta     AUDV0           ; (its low nibble)
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        sta     AUDC0
        lda     SNDFR,x
        sta     AUDF0
        lda     MFRAME
        lsr     a
        bcc     SO2
        inc     SNDE
        bne     SO2
SO1:    lda     #0
        sta     AUDV0
        sta     SNDE
SO2:    ldx     SNDT
        beq     SO9
        dec     SNDC
        bne     SO7
SO3:    lda     TNOTE,x         ; the next note
        cmp     #$FD
        bcc     SO5
        beq     SO4
        cmp     #$FE
        bne     SO6             ; ($FF: a rest)
        lda     #0              ; $FE: the end
        sta     SNDT
        sta     AUDV1
        rts
SO4:    lda     TDUR,x          ; $FD: a loop
        sta     SNDT
        tax
        jmp     SO3
SO5:    pha                     ; a note: AUDC 4 or 12, AUDF
        and     #$1F
        sta     AUDF1
        pla
        and     #$20
        beq     SO5A
        lda     #12-4
SO5A:   clc
        adc     #4
        sta     AUDC1
        lda     #TUNEV
        bne     SO6A
SO6:    lda     #0
SO6A:   sta     AUDV1
        lda     TDUR,x
        sta     SNDC
        inc     SNDT
        rts
SO7:    lda     SNDC            ; a note's last two frames: silent
        cmp     #3
        bcs     SO9
        lda     #0
        sta     AUDV1
SO9:    rts

DSTART:
        INCLUDE "snd.inc"
        END
