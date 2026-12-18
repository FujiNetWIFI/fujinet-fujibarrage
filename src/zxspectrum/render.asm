; render.asm -- the field's dirty cells drawn on the Spectrum's screen
; (src/tms9918/fld.asm keeps the store in the card's RAM, FLD_PAGED, and
; marks the cells and their 2-line blocks dirty, FLD_BLOCKS).
;
; Rows 1-20 are NIRVANA+'s: each 8x2 block has its own attribute, in the
; engine's table (attribs, deltas). Row 0 is plain: a cell is one block of 8
; lines, its attribute at 5800h. A block's pixels are its store's D and F
; bits (sky, dirt, fire) and the tanks over them (field.asm's ovl list);
; its colours come from its band's styles (st_band: field.asm builds them
; for the round's sky and dirt, as tools/zx/mklook_zx.py does):
;
;   sky only      the sky's attribute (a starry sky: the stars, white)
;   dirt only     the dirt's
;   sky and dirt  D on the sky: the band's mixed attribute (the dirt's hue at
;                 the sky's brightness)
;   fire          F: the fire's colour (by row, its phase cycling) on
;                 whichever of sky and dirt has more of the rest, at the
;                 fire's brightness; the cell gets CF_FIRE (field.asm's
;                 fire_step draws it again as the colours move on)
;   a tank        its pixels: the seat's hue on whichever of the rest has
;                 more, at that one's brightness (white where they'd match,
;                 black on white)
;
; A colour code: hue (0-7) | BRIGHT 8. An attribute: BRIGHT 40h, paper << 3,
; ink. A cell under the talk balloon (CF_COVER) is the balloon's: skipped.
;
; IX and IY are kept (zsdcc's).

        SECTION code_user

        PUBLIC  _fld_flush1, _zx_idle, _zx_frame, _st_band, _fire_ph, _st_stars, rd_open
        PUBLIC  rd_row0, mkattr, ovl_bits, _zx_fx_frame, ovl_sel
        PUBLIC  ovl, ovl_n, td, _flash_n, _shake_n, fx_border, _zx_sparks, sk_n
        EXTERN  sparks_, plive, tanks_dirty, fire_on, _zx_frame_body
        EXTERN  _fld_dirty, _fld_rowd, _fld_nd, _fld_live, _zx_slot2
        EXTERN  zl_starb, zl_fire, attribs, deltas
IFDEF ZX_STATS
        EXTERN  _zs_ph, _zs_cells
ENDIF

        defc    FROWS = 21
        defc    PG0 = $D8               ; (fld.asm's FLD_PG0)
        defc    SH_HI = $20
        defc    PORT_PAGE_B = $293B
        defc    CF_COVER = 2
        defc    CF_TANK = 4
        defc    CF_FIRE = 8
        defc    OV_SIZE = 12            ; ovl: x (2), foot, seat, its 8 rows (field.asm fills it)
        defc    TD_SIZE = 6
        defc    SEATS = 10

; pop4: the bits set in a nibble
pop4:   defb    0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

; uint8_t fld_flush1(void): a dirty cell drawn; 0 if there was none
_fld_flush1:
        ld      hl,(_fld_nd)
        ld      a,h
        or      l
        ld      l,a
        ret     z
        push    ix
        push    iy
IFDEF ZX_STATS
        ld      a,(_zs_ph)
        push    af
        ld      a,2             ; ZS_RENDER
        ld      (_zs_ph),a
        ld      hl,(_zs_cells)
        inc     hl
        ld      (_zs_cells),hl
        call    next
        pop     af
        ld      (_zs_ph),a
ELSE
        call    next
ENDIF
        pop     iy
        pop     ix
        ld      l,1
        ret

; void zx_frame(void): a frame's field work (field.asm's zx_frame_body, in its
; FAR page), only when there is some: tanks to place again, a fire burning
_zx_frame:
        ld      a,(_fld_live)
        or      a
        ret     z
        ld      a,(tanks_dirty)
        ld      hl,fire_on
        or      (hl)
        ret     z
        jp      _zx_frame_body

; void zx_idle(void): waiting for a frame: a dirty cell of the field drawn
_zx_idle:
        ld      a,(_fld_live)
        or      a
        ret     z
        jr      _fld_flush1

; next: the next dirty cell after the last one drawn (rows wrap): drawn (or
; skipped), its flags off (the Adam's: not from the top each time, so a cell
; re-marked every frame doesn't keep the rest waiting)
next:   ld      a,(rc_r)
        ld      b,a             ; B the row
        ld      a,(rc_c)
        inc     a
        ld      c,a             ; C the column to start it at
        ld      a,FROWS + 1     ; (the first row twice: its end, then its start)
        ld      (nx_n),a
nx_r:   ld      hl,_fld_rowd
        ld      e,b
        ld      d,0
        add     hl,de
        ld      a,(hl)
        or      a
        jr      z,nx_skip
        ld      (nx_rp),hl
        ld      a,c
        cp      32
        jr      nc,nx_skip
        ld      l,b             ; the row's flags: dirty + r * 32 + c
        ld      h,d
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      e,c
        add     hl,de
        ld      de,_fld_dirty
        add     hl,de
nx_c:   bit     0,(hl)
        jr      nz,nx_cell
        inc     hl
        inc     c
        ld      a,c
        cp      32
        jr      c,nx_c
nx_skip:
        ld      c,0
        inc     b
        ld      a,b
        cp      FROWS
        jr      c,nx_s1
        ld      b,c
nx_s1:  ld      hl,nx_n
        dec     (hl)
        jr      nz,nx_r
        ld      h,c             ; (the count was wrong: it is 0)
        ld      l,c
        ld      (_fld_nd),hl
        ret
nx_cell:
        ld      a,(hl)
        ld      (rc_flag),a
        and     $0E             ; dirty and its blocks off (the other flags stay)
        ld      (hl),a
        ld      (rc_fp),hl
        ld      hl,(nx_rp)
        dec     (hl)
        ld      hl,(_fld_nd)
        dec     hl
        ld      (_fld_nd),hl
        ld      a,b
        ld      (rc_r),a
        ld      a,c
        ld      (rc_c),a
        ld      a,(rc_flag)
        and     CF_COVER
        ret     nz              ; under the balloon
        jp      cell

; ---- a cell ---------------------------------------------------------------------

; cell: row rc_r's column rc_c: its dirty blocks (flag bits 4-7; none: all)
cell:   ld      a,(rc_r)
        rrca
        rrca
        rrca
        and     3
        add     a,PG0           ; its store page in slot 2
        ld      hl,_zx_slot2
        cp      (hl)
        jr      z,cl_pg
        ld      (hl),a
        ld      bc,PORT_PAGE_B
        out     (c),a
cl_pg:  ld      a,(rc_r)
        and     7
        add     a,a
        add     a,SH_HI
        ld      (rc_sh),a       ; its D page in the window
        ld      a,(rc_r)
        and     $18
        or      $40
        ld      (rc_bh),a       ; its bitmap's high byte, line 0
        ld      a,(rc_r)
        and     7
        rrca
        rrca
        rrca
        ld      b,a
        ld      a,(rc_c)
        or      b
        ld      (rc_bl),a       ; and low byte
        ld      a,(rc_c)
        add     a,a
        add     a,a
        add     a,a
        ld      (rc_sl),a       ; its store bytes' low byte, line 0
        ld      a,(rc_r)
        or      a
        jr      nz,cl_mc
        ld      (rc_k),a        ; row 0: one block of 8 lines
        ld      a,8
        ld      (rc_n),a
        ld      hl,(rc_fp)
        res     3,(hl)          ; (drawn whole: CF_FIRE again if it has fire)
        jp      block
cl_mc:  ld      a,2
        ld      (rc_n),a
        ld      a,(rc_flag)
        and     $F0
        jr      nz,cl_m
        ld      a,$F0           ; (no blocks said: all four)
cl_m:   ld      (rc_mask),a
        cp      $F0
        jr      nz,cl_k0
        ld      hl,(rc_fp)
        res     3,(hl)
cl_k0:  xor     a
cl_k:   ld      (rc_k),a
        ld      hl,rc_mask
        bit     4,(hl)
        call    nz,block
        ld      hl,rc_mask
        srl     (hl)
        ld      a,(rc_k)
        inc     a
        cp      4
        jr      c,cl_k
        ret

; block: block rc_k (row 0: the cell) of the cell, rc_n lines
block:  ; its band's styles: st_band + 3 (4r + k) (row 0: band 0)
        ld      a,(rc_r)
        add     a,a
        add     a,a
        ld      b,a
        ld      a,(rc_k)
        add     a,b
        ld      (rc_p),a
        ld      l,a
        ld      h,0
        ld      e,l
        ld      d,h
        add     hl,hl
        add     hl,de
        ld      de,_st_band
        add     hl,de
        ld      a,(hl)
        ld      (b_asky),a
        inc     hl
        ld      a,(hl)
        ld      (b_adirt),a
        inc     hl
        ld      a,(hl)
        ld      (b_amix),a
        ; its lines: D, F, the tanks' bits
        ld      a,(rc_k)
        add     a,a
        ld      (rc_l0),a       ; its first line in the cell
        ld      b,a
        ; (fast: a 2-line block with no tank and no fire: sky, dirt or both)
        ld      a,(rc_n)
        cp      2
        jr      nz,bk_gen
        ld      a,(rc_flag)
        and     CF_TANK
        jr      nz,bk_gen
        ld      a,(rc_sl)
        add     a,b
        ld      l,a
        ld      a,(rc_sh)
        ld      h,a
        inc     h               ; F, both lines
        ld      a,(hl)
        inc     l
        or      (hl)
        dec     h
        jr      nz,bk_gen0
        ld      c,(hl)          ; D, the second line
        dec     l
        ld      b,(hl)          ; the first
        ld      a,b
        or      c
        jr      z,bk_fsk
        ld      a,b
        and     c
        inc     a
        ld      a,(b_adirt)
        jr      z,bk_fz         ; all dirt
        ld      a,(b_amix)
        jr      bk_fput
bk_fsk: ld      a,(_st_stars)
        or      a
        jr      nz,bk_gen0
        ld      a,(b_asky)
bk_fz:  ld      bc,0
bk_fput:
        ld      (b_attr),a
        ld      a,(rc_l0)
        ld      e,a
        ld      a,(rc_bh)
        or      e
        ld      h,a
        ld      a,(rc_bl)
        ld      l,a
        ld      (hl),b
        inc     h
        ld      (hl),c
        jp      pt_mc
bk_gen0:
        ld      a,(rc_l0)
        ld      b,a
bk_gen: ld      a,(rc_sl)
        add     a,b
        ld      l,a
        ld      a,(rc_sh)
        ld      h,a
        ld      de,b_d
        ld      a,(rc_n)
        ld      b,a
bk_rd:  ld      a,(hl)          ; D
        ld      (de),a
        inc     h
        ld      c,(hl)          ; F
        dec     h
        push    hl
        ld      hl,8
        add     hl,de
        ld      (hl),c
        pop     hl
        inc     de
        inc     l
        djnz    bk_rd
        ; the tanks' bits (only where the cell has one: there ovl_bits writes
        ; each of its lines; elsewhere b_t reads 0, cleared only after a tank's)
        ld      a,$FF
        ld      (b_seat),a      ; (none yet)
        ld      a,(rc_flag)
        and     CF_TANK
        jr      nz,bk_tk
        ld      a,(bt_set)
        or      a
        jr      z,bk_cls
        xor     a
        ld      (bt_set),a
        ld      hl,b_t
        ld      b,8
bk_tz:  ld      (hl),a
        inc     hl
        djnz    bk_tz
        jr      bk_cls
bk_tk:  ld      (bt_set),a
        ld      ix,b_t
        ld      a,(rc_r)        ; the first line: 8r + l0
        add     a,a
        add     a,a
        add     a,a
        ld      b,a
        ld      a,(rc_l0)
        add     a,b
        ld      (rc_y),a
        ld      a,(rc_n)
bk_tl:  push    af
        ld      a,(rc_y)
        ld      b,a
        ld      a,(rc_c)
        ld      c,a
        call    ovl_bits        ; (B the line, C the column: A its bits, E the first tank's seat)
        ld      (ix+0),a
        or      a
        jr      z,bk_tn
        ld      a,(b_seat)
        inc     a
        jr      nz,bk_tn
        ld      a,e
        ld      (b_seat),a
bk_tn:  inc     ix
        ld      hl,rc_y
        inc     (hl)
        pop     af
        dec     a
        jr      nz,bk_tl
bk_cls: ; ORs and ANDs over its lines (two: straight through)
        ld      a,(rc_n)
        cp      2
        jr      nz,bk_cl8
        ld      a,(b_d)
        ld      c,a             ; D or
        ld      l,a             ; D and
        ld      a,(b_d+1)
        ld      b,a
        or      c
        ld      c,a
        ld      a,b
        and     l
        ld      l,a
        ld      a,(b_f)
        ld      d,a
        ld      a,(b_f+1)
        or      d
        ld      d,a             ; F or
        ld      a,(b_t)
        ld      e,a
        ld      a,(b_t+1)
        or      e
        ld      e,a             ; T or
        jr      bk_cle
bk_cl8: ld      ix,b_d
        ld      b,a
        xor     a
        ld      c,a             ; D or
        ld      d,a             ; F or
        ld      e,a             ; T or
        dec     a
        ld      l,a             ; D and
bk_or:  ld      a,(ix+0)
        or      c
        ld      c,a
        ld      a,(ix+0)
        and     l
        ld      l,a
        ld      a,(ix+8)
        or      d
        ld      d,a
        ld      a,(ix+16)
        or      e
        ld      e,a
        inc     ix
        djnz    bk_or
bk_cle: ld      a,l
        ld      (b_dand),a
        ld      a,e
        or      a
        jp      nz,bk_tank
        ld      a,d
        or      a
        jp      nz,bk_fire
        ld      a,c
        or      a
        jr      z,bk_sky
        ld      a,(b_dand)
        inc     a
        jr      z,bk_dirt
        ; sky and dirt: D on the sky
        ld      hl,b_d
        call    pat_from
        ld      a,(b_amix)
        jp      put
bk_dirt:
        ld      a,(b_adirt)
        jp      put0
bk_sky: ld      a,(_st_stars)
        or      a
        jr      z,bk_sk0
        ; the stars: line y's byte in column c is zl_starb[(37y + 11 + c) & 255]
        ld      a,(rc_r)
        add     a,a
        add     a,a
        add     a,a
        ld      b,a
        ld      a,(rc_l0)
        add     a,b             ; y
        ld      b,a
        ld      hl,b_p
        ld      a,(rc_n)
        ld      c,a
bk_st:  push    bc
        ld      a,b             ; 37y = 32y + 4y + y
        add     a,a
        add     a,a
        ld      c,a
        add     a,a
        add     a,a
        add     a,a
        add     a,c
        add     a,b
        add     a,11
        ld      c,a
        ld      a,(rc_c)
        add     a,c
        push    hl
        ld      hl,zl_starb
        call    add_hl_a
        ld      a,(hl)
        pop     hl
        ld      (hl),a
        inc     hl
        pop     bc
        inc     b
        dec     c
        jr      nz,bk_st
bk_sk1: ld      a,(b_asky)
        jp      put
bk_sk0: ld      a,(b_asky)
        jp      put0

; a tank: its pixels, the seat's hue on the rest's majority
bk_tank:
        ld      hl,b_t
        call    pat_from
        ; ns: neither D, F nor T; nd: D not T; nf: F not T
        call    counts
        ld      a,(b_nf)        ; paper: fire if it has the most, else dirt if more than sky
        ld      b,a
        ld      a,(b_ns)
        cp      b
        jr      nc,tk_nf
        ld      a,(b_nd)
        cp      b
        jr      nc,tk_nf
        call    fire_code
        jr      tk_p
tk_nf:  ld      a,(b_ns)
        ld      b,a
        ld      a,(b_nd)
        cp      b
        jr      z,tk_s
        jr      c,tk_s
        ld      a,(b_adirt)
        call    code_of
        jr      tk_p
tk_s:   ld      a,(b_asky)
        call    code_of
tk_p:   ld      d,a             ; D the paper's code
        ld      a,(b_seat)
        ld      hl,_seat_hue
        call    add_hl_a
        ld      a,(hl)          ; the seat's hue
        ld      e,a
        ld      a,d
        and     7
        cp      e
        jr      nz,tk_i         ; (the same hue: white, black on white)
        ld      e,7
        cp      e
        jr      nz,tk_i
        ld      e,0
tk_i:   ld      a,d
        and     7
        jr      nz,tk_b
        set     3,e             ; (on black: bright)
        jr      tk_a
tk_b:   ld      a,d
        and     8
        or      e
        ld      e,a
tk_a:   call    mkattr
        jp      put

; fire: F, the fire's colour on whichever of sky and dirt has more of the rest
bk_fire:
        ld      hl,(rc_fp)
        set     3,(hl)          ; CF_FIRE
        ld      hl,b_f
        call    pat_from
        call    counts
        ld      a,(b_ns)
        ld      b,a
        ld      a,(b_nd)
        cp      b
        jr      z,fi_s
        jr      c,fi_s
        ld      a,(b_adirt)
        jr      fi_p
fi_s:   ld      a,(b_asky)
fi_p:   rrca
        rrca
        rrca
        and     7
        ld      d,a             ; the paper's hue
        call    fire_code
        ld      e,a
        and     7
        cp      d
        jr      nz,fi_d
        ld      d,0             ; (the fire's own hue: black)
fi_d:   ld      a,e
        and     8
        or      d
        ld      d,a             ; at the fire's brightness
        call    mkattr
        jp      put

; fire_code: A = the fire's colour code for row rc_r (zl_fire[(r + phase) & 7])
fire_code:
        ld      a,(_fire_ph)
        ld      b,a
        ld      a,(rc_r)
        add     a,b
        and     7
        ld      hl,zl_fire
        call    add_hl_a
        ld      a,(hl)
        ret

; code_of: A = the paper of attribute A as a colour code
code_of:
        ld      b,a
        rrca
        rrca
        rrca
        and     7
        bit     6,b
        ret     z
        or      8
        ret

; mkattr: A = the attribute of ink code E on paper code D (the paper's
; brightness, or the ink's on black)
mkattr: ld      a,d
        and     7
        ld      a,d
        jr      nz,mk_1
        ld      a,e
mk_1:   and     8               ; BRIGHT
        add     a,a
        add     a,a
        add     a,a             ; 40h
        ld      b,a
        ld      a,d
        and     7
        add     a,a
        add     a,a
        add     a,a
        or      b
        ld      b,a
        ld      a,e
        and     7
        or      b
        ret

; counts: b_ns, b_nd, b_nf over the block's lines (the tanks' pixels out)
counts: xor     a
        ld      (b_ns),a
        ld      (b_nd),a
        ld      (b_nf),a
        ld      ix,b_d
        ld      a,(rc_n)
        ld      b,a
ct_l:   ld      a,(ix+16)       ; not T
        cpl
        ld      c,a
        ld      a,(ix+0)        ; D, not T
        and     c
        call    popc
        ld      hl,b_nd
        add     a,(hl)
        ld      (hl),a
        ld      a,(ix+8)        ; F, not T
        and     c
        call    popc
        ld      hl,b_nf
        add     a,(hl)
        ld      (hl),a
        ld      a,(ix+0)        ; neither, not T
        or      (ix+8)
        cpl
        and     c
        call    popc
        ld      hl,b_ns
        add     a,(hl)
        ld      (hl),a
        inc     ix
        djnz    ct_l
        ret

; popc: A = the bits set in A (keeps BC, DE, HL)
popc:   push    hl
        push    de
        ld      d,a
        and     $0F
        ld      hl,pop4
        call    add_hl_a
        ld      e,(hl)
        ld      a,d
        rrca
        rrca
        rrca
        rrca
        and     $0F
        ld      hl,pop4
        call    add_hl_a
        ld      a,(hl)
        add     a,e
        pop     de
        pop     hl
        ret

; pat_from: the pattern = the block's lines from HL (b_d, b_f or b_t: b_d,
; b_f, b_t and b_p follow each other, 8 bytes each, ix + 0, 8, 16)
pat_from:
        ld      de,b_p
        ld      bc,8
        ldir
        ret

; put0: no pixels (the block all one colour) on the screen, attribute A
put0:   ld      (b_attr),a
        ld      a,(rc_l0)
        ld      b,a
        ld      a,(rc_bh)
        or      b
        ld      h,a
        ld      a,(rc_bl)
        ld      l,a
        ld      a,(rc_n)
        ld      b,a
        xor     a
p0_l:   ld      (hl),a
        inc     h
        djnz    p0_l
        jr      pt_at

; put: the pattern's lines on the screen, attribute A
put:    ld      (b_attr),a
        ld      a,(rc_l0)
        ld      b,a
        ld      a,(rc_bh)
        or      b
        ld      h,a
        ld      a,(rc_bl)
        ld      l,a
        ld      de,b_p
        ld      a,(rc_n)
        ld      b,a
pt_l:   ld      a,(de)
        ld      (hl),a
        inc     de
        inc     h
        djnz    pt_l
pt_at:  ld      a,(rc_r)
        or      a
        jr      nz,pt_mc
        ; row 0: plain, at 5800h + c (while a field opens: rd_row0, written after)
        ld      a,(rc_c)
        ld      e,a
        ld      d,0
        ld      hl,$5800
        ld      a,(rd_open)
        or      a
        jr      z,pt_0
        ld      hl,rd_row0
pt_0:   add     hl,de
        ld      a,(b_attr)
        ld      (hl),a
        ret
pt_mc:  ; the engine's table: word (attribs + lin) + deltas[c], lin = 8 + 8r + 2k
        ld      a,(rc_r)
        add     a,a
        add     a,a
        add     a,a
        add     a,8
        ld      b,a
        ld      a,(rc_l0)
        add     a,b
        ld      l,a
        ld      h,0
        ld      de,attribs
        add     hl,de
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        ld      a,(rc_c)
        inc     a
        ld      l,a
        ld      h,deltas/256
        ld      a,(hl)          ; deltas[c] (deltas is 1 past a page: FF01h)
        add     a,e
        ld      e,a
        jr      nc,pt_mc1
        inc     d
pt_mc1: ld      a,(b_attr)
        ld      (de),a
        ret

; ovl_bits: A = the tanks' pixels on line B in column C (render.asm's), E
; the seat of the first with any (IY changes: render.asm's caller keeps it).
; The records that can reach the cell (its column, line B's character row)
; are picked once a cell (os_list); field.asm's allocate, field_open and
; field_off zero ovl_sel when the list changes.
ovl_bits:
        ld      a,b
        ld      (ob_y),a
        ld      a,c             ; dx = x - (8c + 3)
        add     a,a
        add     a,a
        add     a,a
        add     a,3
        ld      (ob_x3),a
        ld      a,c
        inc     a
        ld      hl,ovl_sel
        cp      (hl)
        jr      nz,ob_pick
        ld      a,b
        and     $F8
        ld      hl,os_y
        cp      (hl)
        call    nz,ob_pick1
        jr      ob_go
ob_pick:
        call    ob_pick1
ob_go:  xor     a
        ld      (ob_bits),a
        dec     a
        ld      (ob_seat),a
        ld      a,(os_n)
        or      a
        jr      z,ob_x0
        ld      b,a
        ld      hl,os_list
ob_l:   ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        push    hl
        push    bc
        push    de
        pop     iy
        call    ob_one
        pop     bc
        pop     hl
        djnz    ob_l
ob_x0:  ld      a,(ob_seat)
        ld      e,a
        ld      a,(ob_bits)
        ret

; ob_pick1: os_list = the records whose lines (foot - 8 .. foot - 1) meet
; the character row of line ob_y and whose dx from column C's middle is -7..7
; (B, C, the column's ob_x3 as ovl_bits set them)
ob_pick1:
        ld      a,c
        inc     a
        ld      (ovl_sel),a
        ld      a,(ob_y)
        and     $F8
        ld      (os_y),a
        ld      c,a             ; (C y0)
        xor     a
        ld      (os_n),a
        ld      a,(ovl_n)
        or      a
        ret     z
        ld      b,a
        ld      iy,ovl
        ld      hl,os_list
op_l:   ld      a,(iy+2)        ; foot - y0 - 1 in 0..14: its lines meet the row's
        sub     c
        dec     a
        cp      15
        jr      nc,op_n
        push    hl
        ld      a,(ob_x3)
        ld      e,a
        ld      d,0
        ld      l,(iy+0)
        ld      h,(iy+1)
        or      a
        sbc     hl,de
        ld      a,h
        or      a
        jr      z,op_pos
        inc     a
        jr      nz,op_no
        ld      a,l
        neg
op_pos: cp      8
        jr      nc,op_no
        pop     hl
        push    iy
        pop     de
        ld      (hl),e
        inc     hl
        ld      (hl),d
        inc     hl
        ld      a,(os_n)
        inc     a
        ld      (os_n),a
        jr      op_n
op_no:  pop     hl
op_n:   ld      de,OV_SIZE
        add     iy,de
        djnz    op_l
        ret

; ob_one: record IY's pixels on line ob_y in the column (ob_x3) ORed into
; ob_bits; its seat in ob_seat if it is the first with any
ob_one: ld      a,(ob_y)        ; its line: j = y - (foot - 8), 0-7
        sub     (iy+2)
        add     a,8
        cp      8
        ret     nc
        ld      c,a             ; (j)
        ld      a,(ob_x3)       ; dx = x - (8c + 3): -7 .. 7, or nothing here
        ld      e,a
        ld      d,0
        ld      l,(iy+0)
        ld      h,(iy+1)
        or      a
        sbc     hl,de
        ld      a,h
        or      a
        jr      z,oo_pos
        inc     a               ; (H FFh: dx from -1 to -256)
        ret     nz
        ld      a,l
        neg
        cp      8
        ret     nc
        ld      b,a
        call    ob_row
oo_lft: sla     c
        djnz    oo_lft
        jr      oo_or
oo_pos: ld      a,l
        cp      8
        ret     nc
        ld      b,a
        call    ob_row
        ld      a,b
        or      a
        jr      z,oo_or
oo_r:   srl     c
        djnz    oo_r
oo_or:  ld      a,c
        or      a
        ret     z
        ld      hl,ob_bits
        or      (hl)
        ld      (hl),a
        ld      a,(ob_seat)
        inc     a
        ret     nz
        ld      a,(iy+3)
        ld      (ob_seat),a
        ret
; ob_row: C = record IY's row C (keeps B)
ob_row: push    iy
        pop     hl
        ld      a,c
        add     a,4
        add     a,l
        ld      l,a
        jr      nc,obr_1
        inc     h
obr_1:  ld      c,(hl)
        ret

; void zx_fx_frame(void): the frame interrupt's: the flash's and the shake's
; border (all registers free)
_zx_fx_frame:
        ld      a,(_flash_n)
        or      a
        jr      z,zf_sh
        dec     a
        ld      (_flash_n),a
        ld      a,7
        jr      nz,zf_out
        xor     a
        jr      zf_out
zf_sh:  ld      a,(_shake_n)
        or      a
        ret     z
        dec     a
        ld      (_shake_n),a
        and     2               ; red and black by turns, two frames each
        jr      zf_out
zf_out: ld      (fx_border),a
        out     ($FE),a
        ret

; void zx_sparks(void): the player's sparks (src/z80/pt.asm, PT_SPRITES: the
; store keeps none) on the screen, a frame's: last frame's taken off, then
; each shown spark (SP_SH, at SP_OX, SP_OY) a pixel set in its block, if that
; block shows only sky (its attribute the band's sky one) and the pixel is
; clear: the sky's ink, white. Taken off only where the block's attribute is
; still what it was (a block drawn again since has no spark in it).
        defc    NP = 16                 ; (pt.asm's)
        defc    SP_LIFE = 9
        defc    SP_SH = 11
        defc    SP_OX = 12
        defc    SP_OY = 14
        defc    SP_SIZE = 15
        defc    SK_SIZE = 6             ; sk_list: the byte (2), its bit, the attribute's address (2), its value
_zx_sparks:
        ld      a,(sk_n)        ; last frame's off
        or      a
        jr      z,zs_on
        ld      b,a
        ld      hl,sk_list
zs_off: ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      c,(hl)          ; (the bit)
        inc     hl
        push    de
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      a,(de)          ; the block's attribute as it was?
        cp      (hl)
        inc     hl
        pop     de
        jr      nz,zs_o1
        ld      a,c
        cpl
        ex      de,hl
        and     (hl)
        ld      (hl),a
        ex      de,hl
zs_o1:  djnz    zs_off
zs_on:  xor     a
        ld      (sk_n),a
        ld      a,(_fld_live)
        or      a
        ret     z
        ld      a,(plive)       ; (none live at pt.asm's last step: none to show)
        or      a
        ret     z
        push    ix
        ld      ix,sparks_
        ld      b,NP
zs_l:   push    bc
        ld      a,(ix+SP_LIFE)
        or      a
        jr      z,zs_n
        ld      a,(ix+SP_SH)
        or      a
        jr      z,zs_n
        ld      a,(ix+SP_OX+1)
        or      a
        jr      nz,zs_n
        ld      a,(ix+SP_OY)
        cp      168
        jr      nc,zs_n
        call    zs_one
zs_n:   ld      de,SP_SIZE
        add     ix,de
        pop     bc
        djnz    zs_l
        pop     ix
        ret

; zs_one: spark IX's pixel (A its line) on, if it can be
zs_one: ld      c,a             ; y
        ; its block's attribute's address, and the sky's attribute for it
        cp      8
        jr      nc,zo_mc
        ld      a,(ix+SP_OX)    ; row 0: 5800h + x / 8
        rrca
        rrca
        rrca
        and     31
        ld      e,a
        ld      d,$58
        ld      a,(_st_band)
        jr      zo_at
zo_mc:  and     $FE             ; the engine's: word (attribs + (y & ~1) + 8) + deltas[x / 8]
        add     a,8
        ld      l,a
        ld      h,0
        ld      de,attribs
        add     hl,de
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        ld      a,(ix+SP_OX)
        rrca
        rrca
        rrca
        and     31
        inc     a
        ld      l,a
        ld      h,deltas/256
        ld      a,(hl)
        add     a,e
        ld      e,a
        jr      nc,zo_1
        inc     d
zo_1:   ld      a,c             ; st_band + 3 (y / 2)
        srl     a
        ld      l,a
        ld      h,0
        ld      b,h
        ld      a,l
        add     hl,hl
        add     a,l
        ld      l,a
        jr      nc,zo_2
        inc     h
zo_2:   push    de
        ld      de,_st_band
        add     hl,de
        pop     de
        ld      a,(hl)
zo_at:  ld      b,a             ; B the sky's attribute
        ld      a,(de)
        cp      b
        ret     nz              ; (not a block of sky only)
        ; the bitmap's byte: 40h | (y & C0h) >> 3 | (y & 7), ((y & 38h) << 2) | x / 8
        push    de
        ld      a,c
        and     $C0
        rrca
        rrca
        rrca
        ld      h,a
        ld      a,c
        and     7
        or      h
        or      $40
        ld      h,a
        ld      a,c
        and     $38
        rlca
        rlca
        ld      l,a
        ld      a,(ix+SP_OX)
        rrca
        rrca
        rrca
        and     31
        or      l
        ld      l,a
        ld      a,(ix+SP_OX)    ; its bit
        and     7
        ld      b,$80
        jr      z,zo_b
zo_bl:  srl     b
        dec     a
        jr      nz,zo_bl
zo_b:   ld      a,(hl)
        and     b
        pop     de
        ret     nz              ; (a star there already)
        ld      a,(hl)
        or      b
        ld      (hl),a
        ld      a,(sk_n)        ; noted, for taking it off
        cp      NP
        ret     nc
        push    hl
        ld      c,a
        add     a,a
        add     a,c
        add     a,a             ; * 6
        ld      hl,sk_list
        call    add_hl_a
        pop     bc              ; (the byte)
        ld      (hl),c
        inc     hl
        ld      (hl),b
        inc     hl
        ld      a,(ix+SP_OX)    ; (its bit, again)
        and     7
        ld      c,$80
        jr      z,zo_c
zo_cl:  srl     c
        dec     a
        jr      nz,zo_cl
zo_c:   ld      (hl),c
        inc     hl
        ld      (hl),e
        inc     hl
        ld      (hl),d
        inc     hl
        ld      a,(de)
        ld      (hl),a
        ld      hl,sk_n
        inc     (hl)
        ret

add_hl_a:
        add     a,l
        ld      l,a
        ret     nc
        inc     h
        ret

        EXTERN  _seat_hue

        SECTION bss_user
sk_n:           defs    1
_flash_n:       defs    1
_shake_n:       defs    1
fx_border:      defs    1
ovl_n:          defs    1
ob_y:           defs    1
ob_x3:          defs    1
ob_bits:        defs    1
ob_seat:        defs    1
_fire_ph:       defs    1
_st_stars:      defs    1
rd_open:        defs    1               ; a field is opening: row 0's attributes to rd_row0
rc_r:           defs    1
rc_c:           defs    1
rc_flag:        defs    1
rc_fp:          defs    2
rc_mask:        defs    1
rc_k:           defs    1
rc_n:           defs    1
rc_i:           defs    1
rc_l0:          defs    1
rc_p:           defs    1
rc_y:           defs    1
rc_sh:          defs    1
rc_sl:          defs    1
rc_bh:          defs    1
rc_bl:          defs    1
nx_n:           defs    1
nx_rp:          defs    2
b_asky:         defs    1
b_adirt:        defs    1
b_amix:         defs    1
b_attr:         defs    1
b_dand:         defs    1
b_seat:         defs    1
bt_set:         defs    1       ; b_t has a tank's bits (cleared before a block without)
b_ns:           defs    1
b_nd:           defs    1
b_nf:           defs    1
b_d:            defs    8
b_f:            defs    8
b_t:            defs    8
b_p:            defs    8

; (buffers its code fills before it reads them: in NIRVANA+'s unused bytes,
; F72Eh-FB05h at 20 rows, after its interrupt's code: zxboot.asm's NVGAP)
        SECTION NVGAP
_st_band:       defs    3 * 84          ; a band's attributes: sky only, dirt only, mixed
os_list:        defs    2 * SEATS       ; ovl_bits' records for its cell
os_n:           defs    1
os_y:           defs    1
ovl_sel:        defs    1               ; the cell's column + 1 (0: pick again)
sk_list:        defs    6 * 16
td:             defs    TD_SIZE * SEATS
ovl:            defs    OV_SIZE * SEATS
rd_row0:        defs    32
