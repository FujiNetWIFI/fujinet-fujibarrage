; nsta.asm -- the ZX Spectrum link's frame decoder (nstrans.c's nst_frame),
; in assembly: the bytes read up to a frame's end, the COBS undone as they
; come, then the Fletcher-16 sum checked (the CoCo's src/coco/nsta.asm, on a
; Z80). In C it was the game's largest cost after the field: a seventh of
; the program's time in a game, a third of it while a shot's screen caught up
; (tools/zxgo's profile).
;
;   uint8_t nst_scan(void)  the frame's length (in nst_buf), 255 (bad), or 0
;                           (the bytes ran out first). The state is the C's:
;                           nst_rbuf[nst_rpos..nst_rlen), nst_taken, nst_buf,
;                           and the frame being decoded: nst_dlen (its bytes so
;                           far), nst_drem (data bytes still to come in this
;                           COBS block), nst_dzero (a zero follows the block),
;                           nst_dbad.
;
; IX and IY are kept (zsdcc's).

        SECTION code_user

        PUBLIC  _nst_scan
        EXTERN  _nst_rbuf, _nst_rpos, _nst_rlen, _nst_taken, _nst_buf
        EXTERN  _nst_dlen, _nst_drem, _nst_dzero, _nst_dbad

        defc    FMAX = 136              ; (nstrans.c's: nst_buf's size)

; Registers through the loop: HL the next byte, B the bytes left (0: 256),
; E the room left in nst_buf (FMAX - 1 - dlen: a byte goes in while E > 0),
; D drem, C bit 0 dzero, bit 1 dbad; HL' where the next byte goes.
_nst_scan:
        ld      hl,(_nst_rlen)
        ld      de,(_nst_rpos)
        or      a
        sbc     hl,de           ; the bytes left
        jr      z,sc_none
        jr      c,sc_none
        ld      b,l             ; (256: 0, djnz's 256)
        ld      hl,_nst_rbuf
        add     hl,de
        ld      a,(_nst_dlen)
        exx
        ld      hl,_nst_buf
        add     a,l
        ld      l,a
        jr      nc,sc_b
        inc     h
sc_b:   exx
        ld      a,(_nst_dlen)
        cpl
        add     a,FMAX          ; FMAX - 1 - dlen
        ld      e,a
        ld      a,(_nst_drem)
        ld      d,a
        ld      a,(_nst_dbad)
        or      a
        ld      c,0
        jr      z,sc_z
        set     1,c
sc_z:   ld      a,(_nst_dzero)
        or      a
        jr      z,sc_loop
        set     0,c

sc_loop:
        ld      a,(hl)
        inc     hl
        or      a
        jr      z,sc_end        ; a frame's end
        inc     e
        dec     e
        jr      z,sc_long       ; no room: bad till the next 0
        inc     d
        dec     d
        jr      nz,sc_data
        ; a code byte n: a zero first if the last block's ended in one; then
        ; n - 1 data bytes, and a zero after them unless n is FFh
        bit     0,c
        jr      z,sc_code
        exx
        ld      (hl),0
        inc     hl
        exx
        dec     e
sc_code:
        ld      d,a
        dec     d
        res     0,c
        inc     a
        jr      z,sc_next       ; (FFh)
        set     0,c
        djnz    sc_loop
        jr      sc_out
sc_data:
        exx
        ld      (hl),a
        inc     hl
        exx
        dec     e
        dec     d
sc_next:
        djnz    sc_loop
        jr      sc_out
sc_long:
        set     1,c
        djnz    sc_loop

; the bytes ran out: the state kept for the next read, 0
sc_out: call    save
sc_none:
        ld      l,0
        ret

; a 0: the frame's end. Its length if its sum is right, 255 if not, and 0
; (on to the next) for an empty one
sc_end:
        ld      a,e
        cp      FMAX - 1
        jr      nz,sc_some      ; (bytes in it)
        ld      a,d
        or      a
        jr      nz,sc_some
        bit     1,c
        jr      nz,sc_some
        call    fresh           ; an empty frame: nothing
        djnz    sc_loop
        jr      sc_out
sc_some:
        call    fend            ; A: the length or 255
        push    af
        call    fresh
        call    save
        pop     af
        ld      l,a
        ret

; fresh: a new frame (dlen 0, drem 0, no flags)
fresh:  ld      e,FMAX - 1
        ld      d,0
        ld      c,d
        exx
        ld      hl,_nst_buf
        exx
        ret

; save: the state back, nst_rpos past what was taken (HL), nst_taken on by it
save:   ld      a,FMAX - 1
        sub     e
        ld      (_nst_dlen),a
        ld      a,d
        ld      (_nst_drem),a
        ld      a,c
        and     1
        ld      (_nst_dzero),a
        ld      a,c
        rrca
        and     1
        ld      (_nst_dbad),a
        push    de
        ld      de,_nst_rbuf
        or      a
        sbc     hl,de           ; the new rpos
        ld      de,(_nst_rpos)
        ld      (_nst_rpos),hl
        or      a
        sbc     hl,de           ; how many were taken
        ld      a,(_nst_taken)
        add     a,l
        ld      (_nst_taken),a
        pop     de
        ret

; fend: A = the frame's length, or 255 (bad: a too-long frame, a block cut
; short, under 3 bytes, or the Fletcher-16 sum, mod 255, wrong). Keeps BC,
; DE, HL.
fend:   bit     1,c
        jr      nz,fe_bad
        ld      a,d
        or      a
        jr      nz,fe_bad
        ld      a,FMAX - 1
        sub     e               ; dlen
        cp      3
        jr      c,fe_bad
        sub     2               ; o: the bytes the sum covers
        push    hl
        push    de
        push    bc
        ld      b,a
        ld      c,a
        ld      hl,_nst_buf
        ld      de,0            ; D s1, E s2
fe_l:   ld      a,d             ; s1 += byte, mod 255
        add     a,(hl)
        adc     a,0
        cp      $FF
        jr      nz,fe_1
        xor     a
fe_1:   ld      d,a
        add     a,e             ; s2 += s1, mod 255
        adc     a,0
        cp      $FF
        jr      nz,fe_2
        xor     a
fe_2:   ld      e,a
        inc     hl
        djnz    fe_l
        ld      a,(hl)
        cp      d
        jr      nz,fe_no
        inc     hl
        ld      a,(hl)
        cp      e
        jr      nz,fe_no
        ld      a,c             ; right: o
        pop     bc
        pop     de
        pop     hl
        ret
fe_no:  pop     bc
        pop     de
        pop     hl
fe_bad: ld      a,255
        ret
