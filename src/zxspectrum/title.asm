; title.asm -- the ZX Spectrum's title picture (scr.h's scr_picture): the
; sunset of tools/zx/mktitle_zx.py, its words in it, from card RAM page D6
; (gen/zxspectrum/title.bin, the tape's) shown through the window's slot 2.
; FAR code (page A, with menus.c): scr_picture's stub calls scr_picture_far.
;
; With the engine off and every attribute black, nothing shows while it is
; drawn: rows 1-20's attributes are unpacked into the bitmap's place and put
; into the engine's table, then the bitmap is unpacked over them; rows 0 and
; 21-23 take one attribute each (mktitle_zx.py's PLAIN); then the engine on.
; Slot 2's page is the title's after (zx_slot2 says so: the store's next use
; puts its own back).

        SECTION FARA

        PUBLIC  _scr_picture_far
        EXTERN  _nv_on, _nv_off, _zx_slot2, attribs, deltas

        defc    PG_TITLE = $D6
        defc    PORT_PAGE_B = $293B
        defc    T_BASE = $2000

_scr_picture_far:
        call    _nv_off
        xor     a
        out     ($FE),a
        ld      hl,$5800
        ld      de,$5801
        ld      bc,767
        ld      (hl),a
        ldir
        ld      a,PG_TITLE
        ld      (_zx_slot2),a
        ld      bc,PORT_PAGE_B
        out     (c),a
        ; rows 1-20's attributes: unpacked at 4000h, into the engine's table
        ld      hl,T_BASE + 2
        ld      de,$4000
        call    lzu
        ld      hl,$4000
        ld      b,0             ; the band
sp_b:   push    bc
        push    hl
        ld      a,b             ; its base: the word at attribs + 16 + 2b
        add     a,a
        add     a,16
        ld      l,a
        ld      h,0
        ld      de,attribs
        add     hl,de
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        pop     hl
        ld      c,0             ; the column
sp_c:   push    de
        push    hl
        ld      a,c             ; + deltas[c] (deltas is 1 past a page)
        inc     a
        ld      l,a
        ld      h,deltas/256
        ld      a,(hl)
        pop     hl
        add     a,e
        ld      e,a
        jr      nc,sp_1
        inc     d
sp_1:   ld      a,(hl)
        ld      (de),a
        inc     hl
        pop     de
        inc     c
        ld      a,c
        cp      32
        jr      c,sp_c
        pop     bc
        inc     b
        ld      a,b
        cp      80
        jr      c,sp_b
        ; the bitmap over them
        ld      hl,(T_BASE)
        ld      de,T_BASE
        add     hl,de
        ld      de,$4000
        call    lzu
        ; the plain rows
        ld      hl,$5800        ; 0: white on black
        ld      a,$47
        call    row32
        ld      hl,$5AA0        ; 21: yellow, 22: white, 23: grey
        ld      a,$46
        call    row32
        ld      a,$47
        call    row32
        ld      a,$07
        call    row32
        jp      _nv_on

; row32: 32 attributes from HL = A (HL past them)
row32:  ld      b,32
r32_l:  ld      (hl),a
        inc     hl
        djnz    r32_l
        ret

; lzu: the packed stream at HL to DE (tools/mktitle_coco.py's lz_pack, as
; src/tms9918/lzd.asm unpacks it: a control byte c under 80h is c + 1 bytes
; as they are; 81h-FFh copies (c & 7Fh) + 2 bytes from D + 1 back, D the
; next two bytes, high first; 80h ends it)
lzu:    ld      a,(hl)
        inc     hl
        cp      $80
        ret     z
        jr      c,lz_lit
        and     $7F
        add     a,2
        ld      (lz_n),a
        ld      b,(hl)
        inc     hl
        ld      c,(hl)
        inc     hl
        inc     bc
        push    hl
        ld      h,d
        ld      l,e
        or      a
        sbc     hl,bc
        ld      a,(lz_n)
        ld      c,a
        ld      b,0
        ldir
        pop     hl
        jr      lzu
lz_lit: inc     a
        ld      c,a
        ld      b,0
        ldir
        jr      lzu

lz_n:   defb    0               ; (card RAM: the page is RAM, and its own)

; the picture, its own page (D6): read through slot 2
        SECTION FART
        BINARY  "gen/zxspectrum/title.bin"
