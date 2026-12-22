; nsfast.s -- the per-byte loops of src/osic1p/nstrans.c (the H89's
; src/h89/nsfast.asm, on the Challenger 1P card's pipe at $C200):
;
;   uint8_t ns_collect(void)
;       A reply's bytes off the pipe, as many as wait (256 at most a call):
;       SLIP undone, the header into ns_hdr, the data into
;       ns_dptr[6..ns_dend), the checksum folded into ns_sum. 1 when the
;       reply is to be judged (its header's length is in, or an END came in
;       the middle), 0 when more is to come.
;   void ns_request(void)
;       A request to the card: ns_rq[6] (the header, its checksum byte 0)
;       and ns_rq_data[0..ns_rq_n), checksummed, SLIP-framed and written
;       to the pipe; what is left of an old reply is flushed first. A byte
;       waits a little while the card's queue is full (TXFULL), then goes.
;   uint8_t ns_decode(void)
;       rbuf[rpos..rlen) into nst_buf, the COBS undone (ns_dec: the length
;       so far, the bytes to the next code, a 0 owed, too long), up to and
;       with a 0: 1 when one came (nstrans.c ends the frame), 0 when all
;       were taken. nst_taken counts them.
;   uint8_t __fastcall__ ns_fletcher(uint8_t n)
;       Fletcher-16 (mod 255) of nst_buf[0..n): 1 if nst_buf[n], [n+1]
;       hold it.
;
; The pipe's registers are read and written with plain LDA and STA: an
; NMOS 6502's indexed access reads too, and a read of GETC takes a byte.

        .export _ns_collect, _ns_request, _ns_decode, _ns_fletcher
        .import _ns_got, _ns_sum, _ns_inframe, _ns_esc, _ns_hdr, _ns_dptr, _ns_dend
        .import _nst_buf, _rbuf, _rpos, _rlen, _ns_dec, _nst_taken
        .import _ns_rq, _ns_rq_data, _ns_rq_n, _ns_stuck
        .importzp ptr1, tmp1, tmp2, tmp3, tmp4

PIPE_DATA    = $C200
PIPE_STATUS  = $C201
PIPE_CONTROL = $C201
ST_AVAIL     = $80
CTL_FLUSH    = $08

SL_END    = $C0
SL_ESC    = $DB
SL_ESCEND = $DC
SL_ESCESC = $DD

FMAX      = 136                 ; nstrans.c's nst_buf

dlen  = _ns_dec                 ; the frame being decoded
drem  = _ns_dec + 1
dzero = _ns_dec + 2
dbad  = _ns_dec + 3

.segment "CODE"

; ---- ns_collect ---------------------------------------------------------

_ns_collect:
        lda #0
        sta tmp2                ; bytes this call
co_loop:
        lda PIPE_STATUS
        bmi @avail
        jmp co_more             ; (none waits)
@avail: lda PIPE_DATA
        cmp #SL_END
        bne @notend
        jmp co_end
@notend:
        ldx _ns_inframe
        bne @inframe
        jmp co_next             ; (between replies: dropped)
@inframe:
        ldx _ns_esc
        bne co_unesc
        cmp #SL_ESC
        bne co_byte
        inc _ns_esc
        jmp co_next
co_unesc:
        ldx #0
        stx _ns_esc
        cmp #SL_ESCEND
        bne @esc2
        lda #SL_END
        bne co_byte
@esc2:  cmp #SL_ESCESC
        bne co_byte
        lda #SL_ESC
co_byte:
        sta tmp1
        ldx _ns_got+1           ; got < 6: the header
        bne co_data
        ldx _ns_got
        cpx #6
        bcs co_data
        sta _ns_hdr,x
        cpx #4                  ; got 4 is the checksum: taken as 0
        beq co_count
        bne co_sum
co_data:
        lda _ns_got             ; got < dend: dptr[got]
        cmp _ns_dend
        lda _ns_got+1
        sbc _ns_dend+1
        bcs co_sum              ; (past the room: dropped)
        clc
        lda _ns_dptr
        adc _ns_got
        sta ptr1
        lda _ns_dptr+1
        adc _ns_got+1
        sta ptr1+1
        ldy #0
        lda tmp1
        sta (ptr1),y
co_sum:
        lda tmp1
        clc
        adc _ns_sum
        adc #0                  ; (end around)
        sta _ns_sum
co_count:
        inc _ns_got
        bne @inc
        inc _ns_got+1
@inc:   lda _ns_got+1           ; got >= 6 and its length: judge
        bne @len
        lda _ns_got
        cmp #6
        bcc co_next
@len:   lda _ns_got
        cmp _ns_hdr+2
        bne co_next
        lda _ns_got+1
        cmp _ns_hdr+3
        beq co_judge
co_next:
        inc tmp2
        beq co_more
        jmp co_loop
co_more:
        lda #0
        tax
        rts
co_end:
        ldx _ns_inframe         ; the opening END (or none yet)
        beq co_open
        lda _ns_got
        ora _ns_got+1
        bne co_judge            ; short of its length: judged bad
co_open:
        lda #1
        sta _ns_inframe
        bne co_next
co_judge:
        lda #1
        ldx #0
        rts

; ---- ns_request ---------------------------------------------------------

_ns_request:
        lda _ns_rq_data         ; ptr1 = the data
        sta ptr1
        lda _ns_rq_data+1
        sta ptr1+1
        lda #0                  ; the checksum: an end-around sum
        ldx #0
@hsum:  clc
        adc _ns_rq,x
        adc #0
        inx
        cpx #6
        bne @hsum
        ldy #0
        ldx _ns_rq_n
        beq @sumd
@dsum:  clc
        adc (ptr1),y
        adc #0
        iny
        dex
        bne @dsum
@sumd:  sta _ns_rq+4
        lda #0
        sta _ns_stuck
        lda #CTL_FLUSH          ; what is left of an old reply: away
        sta PIPE_CONTROL
        lda #SL_END
        jsr put
        ldy #0
@hdr:   lda _ns_rq,y
        jsr putesc
        iny
        cpy #6
        bne @hdr
        ldy #0
        lda _ns_rq_n
        sta tmp3
        beq @end
@data:  lda (ptr1),y
        jsr putesc
        iny
        dec tmp3
        bne @data
@end:   lda #SL_END
        ; (falls into put)

; A to the pipe; while the card's queue is full, a little wait (256 looks),
; then it goes all the same (TXFULL is advice). Keeps Y.
put:    sta tmp4
        ldx #0
@full:  lda PIPE_STATUS
        lsr a                   ; (TXFULL is bit 0)
        bcc @go
        dex
        bne @full
        inc _ns_stuck
@go:    lda tmp4
        sta PIPE_DATA
        rts

; A, SLIP-escaped. Keeps Y.
putesc: cmp #SL_END
        beq @e
        cmp #SL_ESC
        bne put
        lda #SL_ESC
        jsr put
        lda #SL_ESCESC
        jmp put
@e:     lda #SL_ESC
        jsr put
        lda #SL_ESCEND
        jmp put

; ---- ns_decode ----------------------------------------------------------

_ns_decode:
        lda _rpos
        cmp _rlen
        bcs de_none             ; (nothing left)
        tax                     ; X = rpos: the next byte
        ldy dlen                ; Y = where it goes in nst_buf
de_loop:
        lda _rbuf,x
        inx
        cmp #0
        beq de_zero
        sta tmp1
        cpy #FMAX - 1
        bcs de_bad
        lda drem
        bne de_data
        lda dzero               ; a code: the 0 owed first
        beq de_code
        lda #0
        sta _nst_buf,y
        iny
de_code:
        lda tmp1                ; (X is the source: A only here)
        sec
        sbc #1
        sta drem
        lda tmp1
        cmp #$FF
        lda #0
        bcs @dz                 ; (FF: no 0 follows)
        lda #1
@dz:    sta dzero
        jmp de_next
de_data:
        dec drem
        lda tmp1
        sta _nst_buf,y
        iny
        jmp de_next
de_bad:
        lda #1
        sta dbad
de_next:
        cpx _rlen
        bcc de_loop
        ; all taken
        sty dlen
        txa
        sec
        sbc _rpos
        clc
        adc _nst_taken
        sta _nst_taken
        stx _rpos
de_none:
        lda #0
        tax
        rts
de_zero:
        sty dlen
        txa                     ; bytes taken, the 0 too
        sec
        sbc _rpos
        clc
        adc _nst_taken
        sta _nst_taken
        stx _rpos
        lda #1
        ldx #0
        rts

; ---- ns_fletcher --------------------------------------------------------

_ns_fletcher:
        sta tmp3                ; n
        lda #0
        sta tmp1                ; s1
        sta tmp2                ; s2
        tay
        cpy tmp3
        beq fl_check
fl_loop:
        lda tmp1
        clc
        adc _nst_buf,y
        adc #0                  ; (256 is 1, mod 255)
        cmp #$FF
        bne @s1
        lda #0
@s1:    sta tmp1
        clc
        adc tmp2
        adc #0
        cmp #$FF
        bne @s2
        lda #0
@s2:    sta tmp2
        iny
        cpy tmp3
        bne fl_loop
fl_check:
        lda _nst_buf,y
        cmp tmp1
        bne fl_bad
        lda _nst_buf+1,y
        cmp tmp2
        bne fl_bad
        lda #1
        ldx #0
        rts
fl_bad: lda #0
        tax
        rts
