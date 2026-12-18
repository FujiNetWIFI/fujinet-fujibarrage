; scr.asm -- the ZX Spectrum's text screens (scr.h): 32 columns by 24 rows of
; 8x8 cells in the Namco font (gen/zxspectrum/font.asm), on the screen's
; bitmap, under NIRVANA+ (isr.asm). Rows 1-20 take four attributes a cell, a
; 2-line band each, from the engine's table (paintC, readC): a title's
; letters run from one colour down to another. Rows 0 and 21-23 take one
; (5800h).
;
; A row's palette is its four band attributes and its plain one. A label's
; letters (scr_label, or bit 7) are yellow where the row's ink is white; a
; name's (field_name) its seat's colour; inverse swaps a cell's ink and
; paper (read back, so whatever the cell was). Each row keeps a bit a cell
; for the cells with letters on them, so a row is cleared a cell at a time.
;
; An attribute: FLASH 80h, BRIGHT 40h, paper << 3, ink (0 black, 1 blue,
; 2 red, 3 magenta, 4 green, 5 cyan, 6 yellow, 7 white). Ink and paper share
; BRIGHT, so a palette's colours are bright or not together.
;
; A text screen runs with the engine off (scr_begin turns it off): every
; palette here is one colour in all four bands, so every row is plain (5800h,
; one attribute a cell) and the program has the whole frame. The engine's
; tables are only written with it on (the field's balloons: scr_put); the
; title and the field fill them before they turn it on.
;
; C's arguments are on the stack (zsdcc); IX and IY are kept.

        SECTION code_user

        PUBLIC  _scr_init, _scr_begin, _scr_row, _scr_text, _scr_label, _scr_inverse
        PUBLIC  _scr_clear_row, _scr_scroll, _scr_show, _seat_attr, _seat_hue
        PUBLIC  scr_rpal, aget, aput, abuf, pal_of, glyph_at, rowbits, bitof, scr_cell, scr_put
        EXTERN  asm_NIRVANAP_paintC, asm_NIRVANAP_readC, _font8, _nv_off, _zx_engine

        defc    PAL_TEXT = 0
        defc    PAL_SEAT = 5
        defc    ROWS = 24
        defc    MC_TOP = 1              ; rows MC_TOP..MC_END-1: the engine's 8x2
        defc    MC_END = 21
        defc    BORDER = 1              ; blue

; ---- the palettes ---------------------------------------------------------------

; TEXT, TITLE, HEAD, HILITE, DIM: the four bands' attributes, the plain one
pals:   defb    $4F, $4F, $4F, $4F, $4F         ; bright white on bright blue
        defb    $57, $56, $56, $16, $56         ; white, yellow, dark yellow on red
        defb    $68, $68, $68, $68, $68         ; black on bright cyan
        defb    $79, $79, $79, $79, $79         ; bright blue on bright white
        defb    $0F, $0F, $0F, $0F, $0F         ; grey on blue
; a seat's row: its colour, an ink that reads on it
_seat_attr:
        defb    $57, $70, $78, $60, $5F, $68, $0F, $30, $38, $20
; a seat's colour as an ink (its tank's hue; bright on a text screen)
_seat_hue:
        defb    2, 6, 7, 4, 3, 5, 1, 6, 7, 4

; pal_of: HL = palette A's 5 bytes (a seat's: its attribute five times, in pbuf)
pal_of: cp      PAL_SEAT
        jr      nc,po_seat
        ld      l,a
        add     a,a
        add     a,a
        add     a,l             ; x5
        ld      hl,pals
        jp      add_hl_a
po_seat:
        sub     PAL_SEAT
        ld      hl,_seat_attr
        call    add_hl_a
        ld      a,(hl)
        ld      hl,pbuf
        ld      (hl),a
        inc     hl
        ld      (hl),a
        inc     hl
        ld      (hl),a
        inc     hl
        ld      (hl),a
        inc     hl
        ld      (hl),a
        ld      hl,pbuf
        ret

add_hl_a:
        add     a,l
        ld      l,a
        ret     nc
        inc     h
        ret

; ---- a cell -------------------------------------------------------------------

; scr_cell: HL = the bitmap byte of row t_row, column C, its first line (keeps BC, DE)
scr_cell:
        ld      a,(t_row)
cell_ra:
        ld      l,a
        and     $18
        or      $40
        ld      h,a
        ld      a,l
        and     7
        rrca
        rrca
        rrca
        or      c
        ld      l,a
        ret

; aget: abuf = the 4 attributes of row t_row, column C (a plain row's one
; four times) (keeps C)
aget:   ld      a,(_zx_engine)
        or      a
        jr      z,ag_p
        ld      a,(t_row)
        cp      MC_TOP
        jr      c,ag_p
        cp      MC_END
        jr      nc,ag_p
        push    bc
        call    lin_of
        ld      bc,abuf
        call    asm_NIRVANAP_readC
        pop     bc
        ret
ag_p:   call    plain
        ld      a,(hl)
        ld      hl,abuf
        ld      (hl),a
        inc     hl
        ld      (hl),a
        inc     hl
        ld      (hl),a
        inc     hl
        ld      (hl),a
        ret

; aput: row t_row, column C's attributes = abuf (a plain row: abuf[0])
; (keeps C)
aput:   ld      a,(_zx_engine)
        or      a
        jr      z,ap_p
        ld      a,(t_row)
        cp      MC_TOP
        jr      c,ap_p
        cp      MC_END
        jr      nc,ap_p
        push    bc
        call    lin_of
        ld      bc,abuf
        call    asm_NIRVANAP_paintC
        pop     bc
        ret
ap_p:   call    plain
        ld      a,(abuf)
        ld      (hl),a
        ret

; lin_of: D the engine's line of row t_row's top (8 + 8 row), E column C
lin_of: ld      a,(t_row)
        add     a,a
        add     a,a
        add     a,a
        add     a,8
        ld      d,a
        ld      e,c
        ret

; plain: HL = 5800h + row * 32 + column C
plain:  ld      a,(t_row)
        ld      l,a
        ld      h,0
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      a,c
        call    add_hl_a
        ld      a,h
        add     a,$58
        ld      h,a
        ret

; apal: abuf = the palette at HL as row t_row shows it (a plain row: its
; plain attribute in abuf[0])
apal:   ld      de,abuf
        ld      a,(_zx_engine)
        or      a
        jr      z,apl_p
        ld      a,(t_row)
        cp      MC_TOP
        jr      c,apl_p
        cp      MC_END
        jr      nc,apl_p
        ld      bc,4
        ldir
        ret
apl_p:  ld      bc,4
        add     hl,bc
        ld      a,(hl)
        ld      (de),a
        ret

; glyph_at: the 8 lines of character A at HL (the bitmap; keeps BC)
glyph_at:
        cp      'a'             ; upper case; outside ' '..'_': '?'
        jr      c,ga_u
        cp      'z'+1
        jr      nc,ga_u
        sub     32
ga_u:   cp      32
        jr      c,ga_q
        cp      96
        jr      c,ga_g
ga_q:   ld      a,'?'
ga_g:   sub     32
        push    hl
        ld      l,a
        ld      h,0
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      de,_font8
        add     hl,de
        ex      de,hl
        pop     hl
        ld      a,(de)              ; (8 lines, unrolled)
        ld      (hl),a
        inc     de
        inc     h
        ld      a,(de)
        ld      (hl),a
        inc     de
        inc     h
        ld      a,(de)
        ld      (hl),a
        inc     de
        inc     h
        ld      a,(de)
        ld      (hl),a
        inc     de
        inc     h
        ld      a,(de)
        ld      (hl),a
        inc     de
        inc     h
        ld      a,(de)
        ld      (hl),a
        inc     de
        inc     h
        ld      a,(de)
        ld      (hl),a
        inc     de
        inc     h
        ld      a,(de)
        ld      (hl),a
        ret

; scr_put: character A at row B, column C, attribute E in all its bands
; (the field's balloon and HUD: field.asm)
scr_put:
        push    de
        push    af
        ld      a,b
        ld      (t_row),a
        call    scr_cell
        pop     af
        call    glyph_at
        pop     de
        ld      hl,abuf
        ld      (hl),e
        inc     hl
        ld      (hl),e
        inc     hl
        ld      (hl),e
        inc     hl
        ld      (hl),e
        jp      aput

; blank8: the cell at HL's 8 lines cleared (keeps BC)
blank8: push    bc
        ld      b,8
        xor     a
bl_l:   ld      (hl),a
        inc     h
        djnz    bl_l
        pop     bc
        ret

; rowbits: HL = DE + row A * 4 (keeps BC, DE)
rowbits:
        add     a,a
        add     a,a
        ex      de,hl
        push    hl
        call    add_hl_a
        pop     de
        ret

; bitof: A = column C's bit, HL moved to its byte (keeps BC, DE)
bitof:  ld      a,c
        rrca
        rrca
        rrca
        and     3
        call    add_hl_a
        ld      a,c
        and     7
        push    bc
        ld      b,a
        ld      a,$80
        jr      z,bo_x
bo_l:   rrca
        djnz    bo_l
bo_x:   pop     bc
        ret

; ---- the screen -----------------------------------------------------------------

; void scr_init(void): the display, at start-up: the text's
_scr_init:
        jp      _scr_begin

; void scr_begin(void): every row clear, its palette TEXT; the engine off
; (black while the bitmap clears: the attributes the engine left are the
; last band of each cell)
_scr_begin:
        ld      a,(_zx_engine)
        or      a
        jr      z,sb_off
        call    _nv_off
        ld      hl,$5800
        ld      de,$5801
        ld      bc,767
        ld      (hl),0
        ldir
sb_off: ld      a,BORDER
        out     ($FE),a
        ld      hl,$4000
        ld      de,$4001
        ld      bc,6143
        ld      (hl),0
        ldir
        ld      hl,scr_rpal
        ld      de,scr_rpal+1
        ld      bc,ROWS*9-1             ; scr_rpal, wrote, inv
        ld      (hl),0
        ldir
        xor     a
sb_r:   push    af
        ld      (t_row),a
        ld      a,PAL_TEXT
        call    row_paint
        pop     af
        inc     a
        cp      ROWS
        jr      c,sb_r
        ret

; row_paint: row t_row's cells all palette A's
row_paint:
        call    pal_of
        call    apal
        ld      a,(_zx_engine)
        or      a
        jr      nz,rp_nv
        ld      c,0             ; (the engine off: the row's 32 at 5800h)
        call    plain
        ld      a,(abuf)
        ld      b,32
rp_f:   ld      (hl),a
        inc     hl
        djnz    rp_f
        ret
rp_nv:  ld      c,0
rp_l:   call    aput
        inc     c
        ld      a,c
        cp      32
        jr      c,rp_l
        ret

; void scr_row(uint8_t row, uint8_t pal): the row's palette (its letters stay;
; inverse ends)
_scr_row:
        ld      hl,2
        add     hl,sp
        ld      a,(hl)
        ld      (t_row),a
        inc     hl
        ld      c,(hl)
        ld      hl,scr_rpal
        call    add_hl_a
        ld      (hl),c
        ld      a,(t_row)
        ld      de,inv
        call    rowbits
        xor     a
        ld      (hl),a
        inc     hl
        ld      (hl),a
        inc     hl
        ld      (hl),a
        inc     hl
        ld      (hl),a
        ld      a,c
        jp      row_paint

; void scr_text(uint8_t row, uint8_t col, const char *s)
; void scr_label(uint8_t row, uint8_t col, const char *s): the same, a
; label's (bit 7, scr.h): yellow where the row's ink is white
_scr_label:
        ld      a,$80
        jr      st_e
_scr_text:
        xor     a
st_e:   ld      (t_lab),a
        ld      hl,2
        add     hl,sp
        ld      a,(hl)
        ld      (t_row),a
        inc     hl
        ld      a,(hl)
        ld      (t_col),a
        inc     hl
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        ld      (t_s),de
        ld      a,(t_row)
        ld      hl,scr_rpal
        call    add_hl_a
        ld      a,(hl)
        call    pal_of
        ld      (t_pal),hl
        ld      a,(_zx_engine)
        or      a
        jp      z,st_fast
st_ch:  ld      a,(t_col)
        cp      32
        ret     nc
        ld      c,a
        ld      hl,(t_s)
        ld      a,(hl)
        or      a
        ret     z
        inc     hl
        ld      (t_s),hl
        ld      b,a
        ld      a,(t_lab)
        or      b
        ld      (t_v),a
        and     $7F
        push    af
        call    scr_cell
        pop     af
        call    glyph_at
        ld      hl,(t_pal)
        call    apal
        ld      a,(t_v)
        bit     7,a
        call    nz,yellow
        ld      a,(t_col)
        ld      c,a
        call    aput
        ld      a,(t_row)       ; written; not inverse
        ld      de,wrote
        call    rowbits
        call    bitof
        or      (hl)
        ld      (hl),a
        ld      de,inv-wrote
        add     hl,de
        ld      a,(t_col)
        ld      c,a
        push    hl
        ld      hl,0            ; (bitof's bit, again, with HL where it was)
        call    bitof
        pop     hl
        cpl
        and     (hl)
        ld      (hl),a
        ld      hl,t_col
        inc     (hl)
        jr      st_ch

; st_fast: scr_text with the engine off (every row plain): the bitmap's and
; 5800h's pointers stepped a letter at a time; the row's wrote and inv bits
; for the letters' columns after
st_fast:
        ld      a,(t_col)
        ld      (t_c0),a
        ld      de,4
        add     hl,de
        ld      a,(hl)          ; the palette's plain attribute
        ld      (t_a),a
        ld      b,a
        and     7
        cp      7
        ld      a,b
        jr      nz,sf_y
        dec     a               ; (a label's letters: yellow where the ink is white)
sf_y:   ld      (t_ay),a
        ld      a,(t_col)
        cp      32
        ret     nc
        ld      c,a
        call    scr_cell
        ld      (t_bm),hl
        call    plain
        ld      (t_at),hl
sf_ch:  ld      a,(t_col)
        cp      32
        jr      nc,sf_end
        ld      hl,(t_s)
        ld      a,(hl)
        or      a
        jr      z,sf_end
        inc     hl
        ld      (t_s),hl
        ld      b,a
        ld      a,(t_lab)
        or      b
        ld      c,a             ; (bit 7: a label's)
        and     $7F
        ld      hl,(t_bm)
        call    glyph_at        ; (keeps BC)
        ld      hl,t_bm         ; (the next cell: the same third, the next byte)
        inc     (hl)
        ld      hl,(t_at)
        ld      a,(t_a)
        bit     7,c
        jr      z,sf_a
        ld      a,(t_ay)
sf_a:   ld      (hl),a
        inc     hl
        ld      (t_at),hl
        ld      hl,t_col
        inc     (hl)
        jr      sf_ch
sf_end: ld      a,(t_c0)        ; columns c0 .. col-1: written, not inverse
        ld      c,a
        ld      a,(t_col)
        sub     c
        ret     z
        ret     c
        ld      d,a             ; (the count)
        ld      a,(t_row)
        push    de
        ld      de,wrote
        call    rowbits
        call    bitof           ; (A the first column's bit, HL its byte)
        pop     de
        ld      e,a
sf_b:   ld      a,(hl)
        or      e
        ld      (hl),a
        push    hl
        ld      bc,inv-wrote
        add     hl,bc
        ld      a,e
        cpl
        and     (hl)
        ld      (hl),a
        pop     hl
        rrc     e               ; the next column's bit (past bit 0: the next byte)
        jr      nc,sf_n
        inc     hl
sf_n:   dec     d
        jr      nz,sf_b
        ret

; yellow: abuf's white inks (7) yellow (6)
yellow: ld      hl,abuf
        ld      b,4
ye_l:   ld      a,(hl)
        and     7
        cp      7
        jr      nz,ye_n
        dec     (hl)
ye_n:   inc     hl
        djnz    ye_l
        ret

; void scr_inverse(uint8_t row, uint8_t col, uint8_t n): n cells highlighted
_scr_inverse:
        ld      hl,2
        add     hl,sp
        ld      a,(hl)
        ld      (t_row),a
        inc     hl
        ld      a,(hl)
        ld      (t_col),a
        inc     hl
        ld      a,(hl)
        ld      (t_n),a
si_l:   ld      a,(t_n)
        or      a
        ret     z
        dec     a
        ld      (t_n),a
        ld      a,(t_col)
        cp      32
        ret     nc
        ld      c,a
        call    aget
        ld      hl,abuf         ; swap each one's ink and paper
        ld      b,4
si_s:   ld      a,(hl)
        and     $C0
        ld      e,a
        ld      a,(hl)
        and     7
        rlca
        rlca
        rlca
        or      e
        ld      e,a
        ld      a,(hl)
        rrca
        rrca
        rrca
        and     7
        or      e
        ld      (hl),a
        inc     hl
        djnz    si_s
        ld      a,(t_col)
        ld      c,a
        call    aput
        ld      a,(t_row)
        ld      de,inv
        call    rowbits
        call    bitof
        xor     (hl)            ; (inverse again: back)
        ld      (hl),a
        ld      hl,t_col
        inc     (hl)
        jr      si_l

; void scr_clear_row(uint8_t row): the row's letters gone, its palette's
; colours back
_scr_clear_row:
        ld      hl,2
        add     hl,sp
        ld      a,(hl)
        ld      (t_row),a
clear_row:
        ld      hl,scr_rpal
        call    add_hl_a
        ld      a,(hl)
        call    pal_of
        call    apal
        ld      c,0
cr_l:   ld      a,(t_row)
        ld      de,wrote
        call    rowbits
        call    bitof
        and     (hl)
        jr      nz,cr_w
        ld      de,inv-wrote
        add     hl,de
        ld      e,a             ; (0)
        ld      a,(t_row)
        push    hl
        ld      hl,0
        call    bitof
        pop     hl
        and     (hl)
        jr      z,cr_n
        jr      cr_a
cr_w:   call    scr_cell
        call    blank8
cr_a:   call    aput
cr_n:   inc     c
        ld      a,c
        cp      32
        jr      c,cr_l
        ld      a,(t_row)
        ld      de,wrote
        call    rowbits
        xor     a
        ld      b,4
cr_z:   ld      (hl),a
        inc     hl
        djnz    cr_z
        ld      de,inv-wrote-4
        add     hl,de
        ld      b,4
cr_z2:  ld      (hl),a
        inc     hl
        djnz    cr_z2
        ret

; void scr_scroll(uint8_t row, uint8_t n, uint8_t up): rows row..row+n-1
; move a row (up: each takes the one under it); the one left over keeps
; what it had (its caller writes it again)
_scr_scroll:
        ld      hl,2
        add     hl,sp
        ld      a,(hl)
        ld      (s_row),a
        inc     hl
        ld      a,(hl)
        ld      (t_n),a
        inc     hl
        ld      a,(hl)
        ld      (t_w),a         ; up
        ld      a,(t_n)
        cp      2
        ret     c
        dec     a
        ld      (t_n),a         ; n - 1 moves
        xor     a
        ld      (s_i),a
ss_l:   ld      a,(t_w)         ; to, from
        or      a
        ld      a,(s_row)
        ld      hl,s_i
        jr      z,ss_dn
        add     a,(hl)          ; up: to = row + i, from = to + 1
        ld      d,a
        inc     a
        ld      e,a
        jr      ss_go
ss_dn:  ld      b,a             ; down: to = row + n - 1 - i, from = to - 1
        ld      a,(t_n)
        add     a,b
        sub     (hl)
        ld      d,a
        dec     a
        ld      e,a
ss_go:  ld      (s_to),de       ; (E from, D to)
        ld      a,e             ; rpal, wrote and inv rows copied
        ld      hl,scr_rpal
        call    add_hl_a
        ld      c,(hl)
        ld      a,d
        ld      hl,scr_rpal
        call    add_hl_a
        ld      (hl),c
        ld      a,(s_to)
        ld      de,wrote
        call    rowbits
        push    hl
        ld      a,(s_to+1)
        ld      de,wrote
        call    rowbits
        ex      de,hl
        pop     hl
        push    hl
        push    de
        ld      bc,4
        ldir
        pop     de
        pop     hl
        ld      bc,inv-wrote
        add     hl,bc
        ex      de,hl
        add     hl,bc
        ex      de,hl
        ld      bc,4
        ldir
        ld      a,(_zx_engine)
        or      a
        jr      nz,ss_nv
        ld      a,(s_to)        ; the engine off: the row's bitmap lines, 32 bytes
        ld      c,0             ; each (unrolled), then its 32 attributes
        call    cell_ra
        push    hl
        ld      a,(s_to+1)
        call    cell_ra
        ex      de,hl
        pop     hl
        ld      b,7             ; (lines 0-6: every glyph's line 7 is blank, and only
ssf_l:  push    hl              ;  glyphs are drawn on a text screen)
        push    de
        ld      c,$FF           ; (LDI counts BC down: B stays the lines')
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        ldi
        pop     de
        pop     hl
        inc     h
        inc     d
        djnz    ssf_l
        ld      a,(s_to)
        ld      (t_row),a
        ld      c,0
        call    plain
        push    hl
        ld      a,(s_to+1)
        ld      (t_row),a
        call    plain
        ex      de,hl
        pop     hl
        ld      bc,32
        ldir
        jr      ss_nx
ss_nv:  ld      c,0             ; each cell: its 8 lines, its attributes
ss_c:   ld      a,(s_to)
        call    cell_ra
        push    hl
        ld      a,(s_to+1)
        call    cell_ra
        ex      de,hl
        pop     hl
        ld      b,8
ss_8:   ld      a,(hl)
        ld      (de),a
        inc     h
        inc     d
        djnz    ss_8
        ld      a,(s_to)
        ld      (t_row),a
        call    aget
        ld      a,(s_to+1)
        ld      (t_row),a
        call    aput
        inc     c
        ld      a,c
        cp      32
        jr      c,ss_c
ss_nx:  ld      hl,s_i
        inc     (hl)
        ld      a,(t_n)
        cp      (hl)
        jp      nz,ss_l
        ret

; void scr_show(void): on, from the next frame (it always is)
_scr_show:
        ret

        SECTION bss_user
scr_rpal:       defs    ROWS
wrote:          defs    ROWS*4
inv:            defs    ROWS*4
abuf:           defs    4
pbuf:           defs    5
t_row:          defs    1
t_col:          defs    1
t_s:            defs    2
t_pal:          defs    2
t_n:            defs    1
t_w:            defs    1
t_v:            defs    1
t_lab:          defs    1
s_row:          defs    1
s_i:            defs    1
s_to:           defs    2               ; from, to
t_c0:           defs    1               ; (st_fast: the first column, the attributes, the pointers)
t_a:            defs    1
t_ay:           defs    1
t_bm:           defs    2
t_at:           defs    2
