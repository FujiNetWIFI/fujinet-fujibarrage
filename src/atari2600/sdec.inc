; sdec.inc -- the decoder's fast path: one COBS frame from (DPTR),Y into
; its parts. THE M0 SPIKE's measure of it: S frames (type, sid, seg, flags,
; off16, data) whose data is appended to the selected path buffer.
;
; A frame is COBS(type, payload, sum1, sum2) then 0 (docs/PROTOCOL.md): a
; decoded frame is at most 128 bytes, so no block reaches 254 and every code
; but the last is followed by an implied 0. The frame's length is found first
; by hopping the codes (the sums are its last two bytes); then the bytes are
; decoded once, each summed (Fletcher-16 mod 255, end-around carry) and the
; data appended, with no per-byte dispatch.
;
; Cells (hop scratch): DPTR (2) the encoded frame, DLEN decoded bytes before
; the sums, DCNT bytes left in the block, DS1/DS2 the sums, DHDR the header
; bytes still to take, DTYPE.

; DFRAME -- decode the frame at DPTR (Y = 0 on entry). Out: carry clear =
; the sums matched; DPTR past the frame's 0.
DFRAME: ldy     #0
; the length: hop the codes to the delimiter
        lda     #0
        sta     DLEN
        sta     DS1
        sta     DS2
DF1:    lda     (DPTR),y        ; a code
        beq     DF3             ; (the delimiter)
        sta     DCNT
        clc
        adc     DLEN            ; its data + its implied 0
        sta     DLEN
        tya
        clc
        adc     DCNT
        tay
        jmp     DF1
DF3:    dec     DLEN            ; the last block has no implied 0
        dec     DLEN            ; ... and the sums are not data
        dec     DLEN
        ldy     #0
        lda     (DPTR),y        ; the first code
        sta     DCNT
        iny
        dec     DCNT
        lda     #6              ; type + sid + seg + flags + off16
        sta     DHDR
; the header, a byte at a time (it may hold codes)
DF4:    jsr     DSUMB           ; (the generic next byte)
        tax
        jsr     DADD
        lda     DHDR
        cmp     #6
        bne     DF4A
        stx     DTYPE
DF4A:   dec     DLEN
        dec     DHDR
        bne     DF4
; the data: one flat loop, a code byte standing for its implied 0. Carry is
; clear throughout (after an end-around `adc #0` it always is; dec, bmi,
; iny, dex and sta leave it).
        ldx     DLEN
        beq     DF9
        clc
DF5:    dec     DCNT            ; 5
        bmi     DF7             ; 2
        lda     (DPTR),y        ; 5
        iny                     ; 2
DF6:    sta     FNRSEL+FH_PATHC ; 4
        adc     DS1             ; 3
        adc     #0              ; 2
        sta     DS1             ; 3
        adc     DS2             ; 3
        adc     #0              ; 2
        sta     DS2             ; 3
        dex                     ; 2
        bne     DF5             ; 3: 39 a byte
        beq     DF9
DF7:    lda     (DPTR),y        ; a code: its block's count, and a 0 now
        iny
        sta     DCNT
        dec     DCNT
        lda     #0
        beq     DF6
DF9:    stx     DLEN
; the sums: the next two decoded bytes (no implied 0 can fall between them
; and the data in a frame this short, unless a sum is itself 0)
        lda     DS1             ; (end-around carry leaves 255 for 0)
        cmp     #$FF
        bne     DF10
        lda     #0
        sta     DS1
DF10:   lda     DS2
        cmp     #$FF
        bne     DF11
        lda     #0
        sta     DS2
DF11:   jsr     DSUMB
        cmp     DS1
        bne     DFBAD
        jsr     DSUMB
        cmp     DS2
        bne     DFBAD
        clc
        bcc     DFEND
DFBAD:  sec
DFEND:  php
        iny                     ; past the delimiter
        tya
        clc
        adc     DPTR
        sta     DPTR
        bcc     DF12
        inc     DPTR+1
DF12:   plp
        rts
; DADD -- A into the sums
DADD:   clc
        adc     DS1
        adc     #0
        sta     DS1
        adc     DS2
        adc     #0
        sta     DS2
        rts
; DSUMB -- the next decoded byte, generically (a code gives its implied 0)
DSUMB:  lda     DCNT
        bne     DSB1
        lda     (DPTR),y
        iny
        sta     DCNT
        dec     DCNT
        lda     #0
        rts
DSB1:   lda     (DPTR),y
        iny
        dec     DCNT
        rts
