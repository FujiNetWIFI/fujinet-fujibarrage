; mark.inc -- a tank's MARK: a dirt-coloured bump (its column, the two rows
; over the surface it stands on) for a tank that gets no sprite this layout
; (3+ share its rows: Checkpoint 1). TX bit 6 says it is drawn. A mark is
; drawn only on air, so taking it off sets the same two bits to air again.
; BUILDJOBS (the jobs bank, the only one that includes this) takes it off
; when the tank gets a sprite, is the shooter or is dead; a terrain pass that
; rewrites its column forgets it (the column's new entry replaced it), and so
; does the decoder when a STATE moves the tank (a fall: its column was just
; settled); when a STATE moves its x (fuel), the decoder takes it off first
; (netdec.asm SFGONE).
TX_MARK EQU     $40

; MKOFF / MKON -- seat X's mark off / on. X kept; A, Y, MTMP, MTMP2, MKM,
; CBD clobbered. (The mask is MKM's, not MTMP's: FBLIT spends MTMP.)
; (The stack: a caller's JSR, these, MKPOKE, FBLIT: 8 bytes.)
MKOFF:  lda     TX,x
        and     #TX_MARK
        beq     MK9
        jsr     MKAT            ; Y = the first row, MKM = the mask
        bcs     MK8
        lda     MKM
        eor     #$FF
        and     (MKP),y
        jsr     MKPOKE
        jsr     MKROW2
        lda     MKM
        eor     #$FF
        and     (MKP),y
        jsr     MKPOKE
MK8:    lda     TX,x
        and     #(~TX_MARK)&$FF
        jmp     MKTX
MK9:    rts
MKON:   lda     TX,x
        and     #TX_MARK
        bne     MK9
        jsr     MKAT
        bcs     MK9
        lda     (MKP),y         ; both rows air, or no mark
        and     MKM
        bne     MK9
        iny
        lda     (MKP),y
        and     MKM
        bne     MK9
        dey
        lda     (MKP),y
        ora     MKM
        jsr     MKPOKE
        jsr     MKROW2
        lda     (MKP),y
        ora     MKM
        jsr     MKPOKE
        ldy     #SIMB           ; (a mark may float: the column is not simple)
        lda     MKM
        eor     #$FF
        and     (MKP),y
        jsr     MKPOKE
        lda     TX,x
        ora     #TX_MARK
MKTX:   pha                     ; TX for seat X (a POKE)
        txa
        clc
        adc     #TXB&$FF
        sta     CBD
        lda     #TXB>>8
        sta     CBD+1
        pla
        stx     MTMP2
        ldx     #0
        ldy     #FB_POKE
        jsr     FBLIT
        ldx     MTMP2
        rts
; MKROW2 -- Y = seat X's second mark row (the surface - 1)
MKROW2: lda     TY,x
        sec
        sbc     #1
        tay
        rts
; MKAT -- seat X's mark: MKP = its column's plane, Y = its first row (the
; surface - 2), MKM = its bit. Carry set: no room (the surface under 2).
MKAT:   lda     TY,x
        cmp     #FROWS+1        ; (under the field: none)
        bcs     MKA9
        sec
        sbc     #2
        bcc     MKA9
        tay
        lda     TX,x
        and     #$3F
        stx     MTMP2
        tax
        lda     MKREG,x         ; the plane's address
        lsr     a
        ora     #FNTEXT>>8
        sta     MKP+1
        lda     #0
        ror     a
        sta     MKP
        lda     MKMSK,x
        sta     MKM
        ldx     MTMP2
        clc
MKA9:   rts
; MKPOKE -- plane byte (MKP),Y = A. X kept, Y not.
MKPOKE: pha
        tya
        clc
        adc     MKP
        sta     CBD
        lda     MKP+1
        and     #$07            ; (the planes' high byte: $18-$1A -> 0-2)
        sta     CBD+1
        pla
        stx     MTMP2
        ldx     #0
        ldy     #FB_POKE
        jsr     FBLIT
        ldx     MTMP2
        rts
MKP     EQU     POOL+25         ; 2 (BUILDJOBS' pool: past its tables)
MKM     EQU     POOL+30
