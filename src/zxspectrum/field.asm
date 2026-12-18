; field.asm -- the field (field.h) on the ZX Spectrum: the round's look,
; the tanks, the HUD and the talk balloon, around the store
; (src/tms9918/fld.asm, FLD_PAGED: card RAM through the window's slot 2)
; and its renderer (render.asm). The Adam's src/tms9918/field.asm, its
; sprites gone: every tank is drawn into the field.
;
; The look: styles builds st_band, three attributes for each 2-line band
; (sky only, dirt only, sky and dirt), from the round's sky and dirt
; palette, the steps tools/zx/mklook_zx.py takes (gen/zxspectrum/look.asm
; has the colours): the sky's colours in bands of equal height down the
; field (row 0 the first), the dirt in strata of its two colours, the deep
; one's stripes in every third 8-line band from level 6 of 12, the deep one
; alone from level 10; a band's dirt never the sky's colour there, nor its
; surface's shade (the dirt's hue at the sky's brightness).
;
; The tanks: field_tank keeps what each is drawn as (td); a frame after any
; change, allocate puts them all on the overlay list (ovl: x, foot, seat,
; its 8 rows) and marks their cells (CF_TANK) dirty, the old ones' too; the
; renderer asks ovl_bits for a line's tank pixels in a cell.
;
; The HUD is rows 21-23 (plain attributes), white on black; a label yellow,
; row 0's name in its seat's colour; only the cells that change written. A
; tank's talk is a balloon of whole cells over it in its seat's colour: the
; cells it covers are the balloon's (CF_COVER) till it goes.
;
; A flash and a shake are the border's: white for a flash's frames, red and
; black by turns for a shake's (the screen can't move), from the frame
; interrupt (zx_fx_frame).
;
; It runs from a FAR page of the card's RAM (slot 1): its entries are
; _NAME_far, reached through the stubs _NAME (gen/zxspectrum/farstub.asm).
; What the renderer and the frame interrupt need (ovl_bits, the overlay
; list, zx_fx_frame) is render.asm's, resident.
;
; C's arguments are on the stack (zsdcc: right to left, a byte as a byte);
; IX and IY are kept.

        SECTION FARF                    ; (a FAR page: tools/zx/build.mk's stubs, _NAME -> _NAME_far)

        INCLUDE "proto.inc"

        PUBLIC  fire_on, tanks_dirty    ; (ply.asm sets fire_on each frame: field_fire, not FAR;
                                        ;  render.asm's zx_frame reads both)
        PUBLIC  _field_init_far, _field_loading_far, _field_open_far, _field_off_far, _field_column_far, _field_columns_far, _field_plot_far
        PUBLIC  _field_get_far, _field_swap_far, _field_span_far, _field_ellipse_far, _field_tank_far, _field_colours_far, _zx_frame_body_far
        PUBLIC  _field_name_far, _field_status_far, _field_status_hi_far, _field_status_clear_far, _field_balloon_far, _field_flash_far, _field_fire_far
        EXTERN  ovl, ovl_n, td, _flash_n, _shake_n, fx_border, sk_n, ovl_sel

        EXTERN  _fx, _fy, _fx1, _fv, _fold, _fent, _ex, _ey, _erx, _ery, _emode
        EXTERN  _fld_cols, _fld_ncols
IFDEF ZX_STATS
        EXTERN  _zs_fire, _zs_fscan
ENDIF
        EXTERN  _fld_col, _fld_plot, _fld_get, _fld_swap, _fld_hspan, _fld_ellipse
        EXTERN  _fld_clear, _fld_mark_all, _fld_flush1, _fld_live, _fld_dirty, _fld_rowd, _fld_nd
        EXTERN  _st_band, _st_stars, _fire_ph, rd_open, rd_row0
        EXTERN  zl_skies, zl_dirts, zl_tanks
        EXTERN  _seat_hue, scr_put, _st, _my_seat, _tk
        EXTERN  _nv_on, _nv_off, _zx_engine

        defc    FIELD_H = 168
        defc    HUD_ROW = 21
        defc    BANDS = 84
        defc    TOP_LEVELS = 10         ; (mklook_zx.py's)
        defc    GREY = 7                ; (w: grey; Y: bright yellow)
        defc    BYELLOW = 14
        defc    BWHITE = 15
        defc    CF_COVER = 2
        defc    CF_TANK = 4
        defc    CF_FIRE = 8
        defc    FIRE_EVERY = 16         ; frames a step of the fire's colours
        defc    FROWS = 21
        defc    TD_SIZE = 6             ; td: x (2), y, angle, on, me
        defc    OV_SIZE = 12            ; ovl: x (2), foot, seat, its 8 rows
        defc    LMAX = 30               ; the balloon's line
        defc    A_HUD = $47             ; bright white on black
        defc    A_HUDHI = $78           ; black on bright white
        defc    A_LABEL = $46           ; bright yellow on black

; ---- the round's look --------------------------------------------------------------

; at_bright: A = hue E at code C's brightness (a black C: bright)
at_bright:
        ld      a,c
        and     7
        ld      a,c
        jr      nz,ab_1
        ld      a,8
ab_1:   and     8
        or      e
        ret

; attr_of: A = the attribute of ink code E on paper code D (render.asm's mkattr)
        EXTERN  mkattr

; styles: st_band for sky C, dirt palette B
styles: ld      a,b
        and     7
        add     a,a
        ld      hl,zl_dirts
        call    add_hl_a
        ld      a,(hl)
        ld      (sy_top),a
        inc     hl
        ld      a,(hl)
        ld      (sy_deep),a
        ld      a,c
        and     7
        ld      (sy_sky),a
        add     a,a
        add     a,a
        add     a,a             ; * 8
        ld      hl,zl_skies
        call    add_hl_a
        ld      a,(hl)
        ld      (sy_n),a
        inc     hl
        ld      (sy_s),hl       ; its colours
        ld      a,(sy_sky)
        cp      SKY_STARS
        ld      a,0
        jr      nz,sy_ns
        inc     a
sy_ns:  ld      (_st_stars),a
        xor     a
        ld      (sy_p),a
        ld      (sy_q),a
        ld      (sy_acc),a
        ld      (sy_l7),a
        ld      (sy_lv),a
        ld      (sy_c4),a
        ld      (sy_c3),a
        ld      (sy_m3),a
        ld      hl,_st_band
        ld      (sy_out),hl
sy_band:
        ; the sky: the first colour in row 0, then s[p * n / 84]
        ld      hl,(sy_s)
        ld      a,(sy_p)
        cp      4
        jr      c,sy_s0
        ld      a,(sy_q)
        call    add_hl_a
sy_s0:  ld      a,(hl)
        ld      (sy_sc),a
        ; the dirt: level p / 7, + 4 in every third 4-band stripe
        ld      a,(sy_c3)
        cp      1
        ld      a,(sy_lv)
        jr      nz,sy_l
        add     a,4
sy_l:   cp      TOP_LEVELS
        ld      a,(sy_top)
        jr      c,sy_d
        ld      a,(sy_deep)
sy_d:   ld      b,a             ; B: d
        ld      a,(sy_sc)
        cp      b
        jr      nz,sy_dok       ; never the sky's colour: the other one,
        ld      a,(sy_top)
        cp      b
        ld      a,(sy_deep)
        jr      z,sy_d2
        ld      a,(sy_top)
sy_d2:  ld      b,a
        ld      a,(sy_sc)
        cp      b
        jr      nz,sy_dok       ; else grey (yellow on a grey sky)
        ld      b,GREY
        cp      b
        jr      nz,sy_dok
        ld      b,BYELLOW
sy_dok: ld      a,b
        ld      (sy_dc),a
        ; the surface's shade: the dirt's hue at the sky's brightness, not the sky's
        and     7
        ld      e,a
        ld      a,(sy_sc)
        ld      c,a
        call    at_bright
        cp      c
        jr      nz,sy_mok
        ld      a,(sy_dc)       ; the other dirt colour's hue
        ld      b,a
        ld      a,(sy_deep)
        cp      b
        ld      a,(sy_top)
        jr      z,sy_m2
        ld      a,(sy_deep)
sy_m2:  and     7
        ld      e,a
        call    at_bright
        cp      c
        jr      nz,sy_mok
        ld      a,c             ; a black outline, or white on a black sky
        and     7
        ld      a,0
        jr      nz,sy_mok
        ld      a,BWHITE
sy_mok: ld      (sy_mc),a
        ; the attributes: sky only (its stars' ink: white, a grey band in three)
        ld      hl,(sy_out)
        ld      a,(sy_sc)
        ld      d,a
        and     7
        jr      z,sy_ak
        ld      e,7
        jr      sy_ak2
sy_ak:  ld      a,(sy_m3)
        or      a
        ld      e,7             ; (w)
        jr      z,sy_ak2
        ld      e,BWHITE
sy_ak2: push    hl
        call    mkattr
        pop     hl
        ld      (hl),a
        inc     hl
        ; dirt only
        ld      a,(sy_dc)
        ld      d,a
        ld      e,a
        push    hl
        call    mkattr
        pop     hl
        ld      (hl),a
        inc     hl
        ; sky and dirt: the shade on the sky (a black sky: the dirt's own)
        ld      a,(sy_sc)
        ld      d,a
        and     7
        ld      a,(sy_mc)
        jr      nz,sy_am
        ld      a,(sy_dc)
sy_am:  ld      e,a
        push    hl
        call    mkattr
        pop     hl
        ld      (hl),a
        inc     hl
        ld      (sy_out),hl
        ; the counters on
        ld      a,(sy_n)        ; q = p * n / 84
        ld      b,a
        ld      a,(sy_acc)
        add     a,b
        cp      BANDS
        jr      c,sy_q1
        sub     BANDS
        ld      hl,sy_q
        inc     (hl)
sy_q1:  ld      (sy_acc),a
        ld      hl,sy_l7        ; lv = p / 7
        inc     (hl)
        ld      a,(hl)
        cp      7
        jr      c,sy_l71
        ld      (hl),0
        ld      hl,sy_lv
        inc     (hl)
sy_l71: ld      hl,sy_c4        ; c3 = (p / 4) % 3
        inc     (hl)
        ld      a,(hl)
        cp      4
        jr      c,sy_c41
        ld      (hl),0
        ld      hl,sy_c3
        inc     (hl)
        ld      a,(hl)
        cp      3
        jr      c,sy_c41
        ld      (hl),0
sy_c41: ld      hl,sy_m3        ; m3 = p % 3
        inc     (hl)
        ld      a,(hl)
        cp      3
        jr      c,sy_m31
        ld      (hl),0
sy_m31: ld      hl,sy_p
        inc     (hl)
        ld      a,(hl)
        cp      BANDS
        jp      c,sy_band
        xor     a
        ld      (_fire_ph),a
        ret

; HL += A
add_hl_a:
        add     a,l
        ld      l,a
        ret     nc
        inc     h
        ret

; ---- the field ------------------------------------------------------------------

; void field_init(void)
_field_init_far:
        xor     a
        ld      (_fld_live),a
        call    _fld_clear
        ld      bc,SKY_GRADIENT
        jp      styles

; void field_loading(void): (the store isn't the screen: a field that comes
; over a text screen fills it, and field_open draws it)
_field_loading_far:
        ret

; void field_open(uint8_t sky, uint8_t pal): the field drawn whole with the
; engine off (all the frame's time; the screen black meanwhile), then on
_field_open_far:
        ld      hl,2
        add     hl,sp
        ld      c,(hl)
        inc     hl
        ld      b,(hl)
        call    styles
        call    _nv_off
        xor     a
        ld      (fx_border),a
        out     ($FE),a
        ld      hl,$5800        ; every attribute black
        ld      de,$5801
        ld      bc,767
        ld      (hl),a
        ldir
        ld      hl,_fld_dirty
        ld      de,_fld_dirty+1
        ld      bc,21 * 32 - 1
        ld      (hl),a
        ldir
        ld      (b_on),a
        ld      (ovl_n),a
        ld      (ovl_sel),a     ; (render.asm's pick of records: again)
        ld      (fire_on),a
        ld      (sk_n),a        ; (the sparks' pixels: the field is drawn whole)
        inc     a
        ld      (_fld_live),a
        ld      (rd_open),a
        call    _fld_mark_all
fo_draw:
        call    _fld_flush1
        ld      a,l
        or      a
        jr      nz,fo_draw
        xor     a
        ld      (rd_open),a
        ld      hl,rd_row0
        ld      de,$5800
        ld      bc,32
        ldir
        call    hud_reset
        ld      a,1
        ld      (tanks_dirty),a
        jp      _nv_on

; void field_off(void): a text screen comes up
_field_off_far:
        xor     a
        ld      (sk_n),a
        ld      (_fld_live),a
        ld      (b_on),a
        ld      (ovl_n),a
        ld      (ovl_sel),a
        ld      (_flash_n),a
        ld      (_shake_n),a
        ret

; void field_column(uint16_t x, const uint8_t *entry)
_field_column_far:
        ld      hl,2
        add     hl,sp
        call    word
        ld      (_fx),de
        call    word
        ld      (_fent),de
        jp      _fld_col

; void field_columns(uint16_t x, const uint8_t *entry, uint16_t n): n
; columns from x, their entries one after another (fld_cols: the columns
; of a byte written together, 128 at a time)
_field_columns_far:
        ld      hl,2
        add     hl,sp
        call    word
        ld      (_fx),de
        call    word
        ld      (_fent),de
        call    word            ; DE n
fcs_l:  ld      a,d
        or      e
        ret     z
        ld      hl,128
        ex      de,hl
        or      a
        sbc     hl,de           ; n - 128
        jr      nc,fcs_k        ; (128 of them, n - 128 left)
        add     hl,de
        ld      e,l             ; (all n)
        ld      hl,0
fcs_k:  push    hl
        ld      a,e
        ld      (_fld_ncols),a
        call    _fld_cols       ; (fx, fent past them)
        pop     de
        jr      fcs_l

; word: DE = (HL), HL past it
word:   ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ret

; xy: fx, fy from the stack at HL
xy:     call    word
        ld      (_fx),de
        call    word
        ld      (_fy),de
        ret

; void field_plot(int16_t x, int16_t y, uint8_t v)
_field_plot_far:
        ld      hl,2
        add     hl,sp
        call    xy
        ld      a,(hl)
        ld      (_fv),a
        jp      _fld_plot

; uint8_t field_get(int16_t x, int16_t y)
_field_get_far:
        ld      hl,2
        add     hl,sp
        call    xy
        jp      _fld_get

; void field_swap(int16_t x, int16_t y, uint8_t from, uint8_t to)
_field_swap_far:
        ld      hl,2
        add     hl,sp
        call    xy
        ld      a,(hl)
        ld      (_fold),a
        inc     hl
        ld      a,(hl)
        ld      (_fv),a
        jp      _fld_swap

; void field_span(int16_t y, int16_t x0, int16_t x1, uint8_t v)
_field_span_far:
        ld      hl,2
        add     hl,sp
        call    word
        ld      (_fy),de
        call    word
        ld      (_fx),de
        call    word
        ld      (_fx1),de
        ld      a,(hl)
        ld      (_fv),a
        jp      _fld_hspan

; void field_ellipse(int16_t x, int16_t y, uint8_t rx, uint8_t ry, uint8_t v, uint8_t mode)
_field_ellipse_far:
        ld      hl,2
        add     hl,sp
        call    word
        ld      (_ex),de
        call    word
        ld      (_ey),de
        ld      a,(hl)          ; rx: 0 is 1
        or      a
        jr      nz,fe_rx
        inc     a
fe_rx:  ld      (_erx),a
        inc     hl
        ld      a,(hl)          ; ry: 1-200
        or      a
        jr      nz,fe_ry
        inc     a
fe_ry:  cp      201
        jr      c,fe_ry2
        ld      a,200
fe_ry2: ld      (_ery),a
        inc     hl
        ld      a,(hl)
        ld      (_fv),a
        inc     hl
        ld      a,(hl)
        ld      (_emode),a
        jp      _fld_ellipse

; ---- cells -------------------------------------------------------------------

; cell_dirty: cell HL (r * 32 + c) dirty, all its blocks (keeps BC, DE)
cell_dirty:
        push    de
        ld      de,_fld_dirty
        add     hl,de
        ld      a,(hl)
        or      $F0
        ld      (hl),a
        bit     0,(hl)
        jr      nz,cd_x
        set     0,(hl)
        or      a
        sbc     hl,de           ; (the cell again)
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      a,h             ; its row: cell >> 5
        ld      hl,_fld_rowd
        call    add_hl_a
        inc     (hl)
        ld      hl,(_fld_nd)
        inc     hl
        ld      (_fld_nd),hl
cd_x:   pop     de
        ret

; cell_at: HL = r * 32 + c for row A, column C (keeps BC, DE)
cell_at:
        ld      l,a
        ld      h,0
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      a,c
        jp      add_hl_a

; ---- the tanks ------------------------------------------------------------------

; void field_tank(uint8_t s, uint8_t draw): tk[s] as it is drawn (or off)
_field_tank_far:
        ld      hl,2
        add     hl,sp
        ld      a,(hl)
        ld      (ft_s),a
        ld      c,a
        inc     hl
        ld      a,(hl)          ; draw
        or      a
        jr      z,ft_o
        call    tk_at
        ld      a,(hl)          ; tk[s].on
        or      a
        jr      z,ft_o
        ld      a,1
ft_o:   ld      (ft_new+4),a
        ld      hl,ft_new       ; x, y, angle: tk's, or 0s when off
        ld      b,4
ft_z:   ld      (hl),0
        inc     hl
        djnz    ft_z
        inc     hl
        ld      (hl),0          ; (me)
        or      a
        jr      z,ft_cmp
        call    tk_at
        inc     hl
        ld      de,ft_new
        ld      bc,4
        ldir
        ld      a,(ft_s)
        ld      c,a
        ld      a,(_my_seat)
        cp      c
        jr      nz,ft_cmp
        ld      a,1
        ld      (ft_new+5),a
ft_cmp: ld      a,(ft_s)        ; the same as drawn: nothing
        ld      c,a
        call    td_at
        ld      de,ft_new
        ld      b,TD_SIZE
ft_c:   ld      a,(de)
        cp      (hl)
        jr      nz,ft_cp
        inc     de
        inc     hl
        djnz    ft_c
        ret
ft_cp:  call    td_at
        ex      de,hl
        ld      hl,ft_new
        ld      bc,TD_SIZE
        ldir
; void field_colours(void): the tanks moved: drawn again
_field_colours_far:
        ld      a,1
        ld      (tanks_dirty),a
        ret

; tk_at: HL = &tk[C] (5 bytes each: on, x (2), y, angle)
tk_at:  ld      a,c
        add     a,a
        add     a,a
        add     a,c
        ld      hl,_tk
        jp      add_hl_a

; td_at: HL = &td[C]
td_at:  ld      a,c
        add     a,a
        add     a,c
        add     a,a
        ld      hl,td
        jp      add_hl_a

; ovl_cells: the cells of a tank at x DE, foot y A: CF_TANK set (C 1) or
; cleared (C 0), each drawn again
ovl_cells:
        ld      (oc_set),bc
        ld      (oc_y),a
        ld      hl,-3
        add     hl,de           ; x0
        bit     7,h
        ld      a,0
        jr      nz,oc_c0
        ld      a,l
        srl     h
        rra
        srl     h
        rra
        srl     h
        rra
oc_c0:  ld      (oc_cx0),a
        ld      hl,4
        add     hl,de           ; x0 + 7
        bit     7,h
        ret     nz              ; (all off the left)
        ld      a,l
        srl     h
        rra
        srl     h
        rra
        srl     h
        rra
        cp      32
        jr      c,oc_c1
        ld      a,31
oc_c1:  ld      (oc_cx1),a
        ld      a,(oc_y)        ; y0 = y - 8; rows (y0 < 0 ? 0 : y0 / 8) .. (y - 1) / 8
        or      a
        ret     z
        sub     8
        jr      nc,oc_r0
        xor     a
oc_r0:  rrca
        rrca
        rrca
        and     31
        ld      (oc_r),a
        ld      a,(oc_y)
        dec     a
        rrca
        rrca
        rrca
        and     31
        cp      21
        jr      c,oc_r1
        ld      a,20
oc_r1:  ld      (oc_r1v),a
oc_row: ld      a,(oc_cx0)
        ld      (oc_c),a
oc_col: ld      a,(oc_c)
        ld      c,a
        ld      a,(oc_r)
        call    cell_at
        push    hl
        ld      de,_fld_dirty
        add     hl,de
        ld      a,(oc_set)
        or      a
        jr      z,oc_clr
        set     2,(hl)
        jr      oc_d
oc_clr: res     2,(hl)
oc_d:   pop     hl
        call    cell_dirty
        ld      hl,oc_c         ; (the column it was: the last?)
        ld      a,(hl)
        inc     (hl)
        ld      hl,oc_cx1
        cp      (hl)
        jr      nz,oc_col
        ld      hl,oc_r
        ld      a,(hl)
        inc     (hl)
        ld      hl,oc_r1v
        cp      (hl)
        jr      nz,oc_row
        ret

; allocate: every tank on the overlay list (yours first, then the turn's,
; then the rest: where two overlap, the first's colour wins); the old
; list's cells and the new one's drawn again
allocate:
        ld      a,(ovl_n)
        or      a
        jr      z,al_new
        ld      b,a
        ld      hl,ovl
al_old: push    bc
        push    hl
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      a,(hl)
        ld      c,0
        call    ovl_cells
        pop     hl
        ld      de,OV_SIZE
        add     hl,de
        pop     bc
        djnz    al_old
al_new: xor     a
        ld      (ovl_n),a
        ld      (ovl_sel),a
        ld      (tanks_dirty),a
        ld      a,(_my_seat)
        cp      SEATS
        call    c,al_one
        ld      a,(_st+OFF_TURN)
        cp      SEATS
        jr      nc,al_rest
        ld      hl,_my_seat
        cp      (hl)
        call    nz,al_one
al_rest:
        xor     a
al_r:   push    af
        ld      hl,_my_seat
        cp      (hl)
        jr      z,al_skip
        ld      hl,_st+OFF_TURN
        cp      (hl)
        call    nz,al_one
al_skip:
        pop     af
        inc     a
        cp      SEATS
        jr      c,al_r
        ret

; al_one: tank A onto the list, if it is on
al_one: ld      c,a
        ld      (al_s),a
        call    td_at
        ld      (al_td),hl
        inc     hl
        inc     hl
        inc     hl
        inc     hl
        ld      a,(hl)          ; on
        or      a
        ret     z
        dec     hl
        dec     hl
        ld      a,(hl)          ; y (at most the field's lines)
        cp      FIELD_H + 1
        jr      c,ao_y
        ld      a,FIELD_H
ao_y:   ld      (al_y),a
        ld      a,(ovl_n)       ; its record
        ld      b,a
        add     a,a
        add     a,b
        add     a,a
        add     a,a             ; (* 12)
        ld      hl,ovl
        call    add_hl_a
        push    hl
        ld      hl,(al_td)
        ld      e,(hl)
        inc     hl
        ld      d,(hl)          ; x
        inc     hl
        inc     hl
        ld      a,(hl)          ; angle: its image (angle + 5) / 10, + 19 if ours
        cp      181
        jr      c,ao_a
        ld      a,180
ao_a:   add     a,5
        ld      b,-1
ao_d:   inc     b
        sub     10
        jr      nc,ao_d
        inc     hl
        inc     hl
        ld      a,(hl)          ; me
        or      a
        ld      a,b
        jr      z,ao_m
        add     a,19
ao_m:   ld      l,a
        ld      h,0
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      bc,zl_tanks
        add     hl,bc
        ex      (sp),hl         ; (the image's rows on the stack, the record in HL)
        ld      (hl),e
        inc     hl
        ld      (hl),d
        inc     hl
        ld      a,(al_y)
        ld      (hl),a
        inc     hl
        ld      a,(al_s)
        ld      (hl),a
        inc     hl
        ex      de,hl
        pop     hl
        push    bc
        ld      bc,8
        ldir
        pop     bc
        ld      hl,(al_td)
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        ld      a,(al_y)
        ld      c,1
        call    ovl_cells
        ld      hl,ovl_n
        inc     (hl)
        ret

; ---- the frame ----------------------------------------------------------------

; void zx_frame_body(void): a frame came: the tanks if they changed, the fire
; (render.asm's zx_frame calls it only then)
_zx_frame_body_far:
        ld      a,(_fld_live)
        or      a
        ret     z
        ld      a,(tanks_dirty)
        or      a
        call    nz,allocate
        ld      a,(fire_on)
        or      a
        ret     z
; fire_step: every FIRE_EVERY frames, the fire's colours a row on and the
; cells drawn with fire (CF_FIRE) drawn again
fire_step:
        ld      hl,fire_t
        inc     (hl)
        ld      a,(hl)
        cp      FIRE_EVERY
        ret     c
        ld      (hl),0
IFDEF ZX_STATS
        ld      hl,(_zs_fscan)
        inc     hl
        ld      (_zs_fscan),hl
ENDIF
        ld      hl,_fire_ph
        inc     (hl)
        ld      hl,_fld_dirty
        ld      de,0            ; (the cell)
        ld      c,FROWS
fs_r:   ld      b,32
fs_c:   bit     3,(hl)
        call    nz,fs_hit
        inc     hl
        inc     de
        djnz    fs_c
        dec     c
        jr      nz,fs_r
        ret
fs_hit: push    hl
IFDEF ZX_STATS
        ld      hl,(_zs_fire)
        inc     hl
        ld      (_zs_fire),hl
ENDIF
        ex      de,hl
        push    hl
        call    cell_dirty
        pop     hl
        ex      de,hl
        pop     hl
        ret

; void field_flash(uint8_t frames)
_field_flash_far:
        ld      hl,2
        add     hl,sp
        ld      a,(hl)
        inc     a
        ld      (_flash_n),a
        ret

; void field_fire(uint8_t on)
_field_fire_far:
        ld      hl,2
        add     hl,sp
        ld      a,(hl)
        ld      (fire_on),a
        ret

; ---- the HUD: the screen's last three rows ------------------------------------

hud_reset:
        xor     a
        ld      (nm_n),a
        ld      (nm_n+1),a
        ld      (nm_n+2),a
        ld      b,3
hr_r:   push    bc
        ld      a,24
        sub     b
        ld      b,a             ; row 21, 22, 23
        ld      c,0
hr_c:   push    bc
        ld      a,' '
        ld      e,A_HUD
        call    scr_put
        pop     bc
        inc     c
        ld      a,c
        cp      32
        jr      c,hr_c
        pop     bc
        djnz    hr_r
        ld      hl,hud_ch
        ld      de,hud_ch+1
        ld      bc,95
        ld      (hl),' '
        ldir
        ld      hl,hud_at
        ld      de,hud_at+1
        ld      bc,95
        ld      (hl),A_HUD
        ldir
        ld      hl,rp_c0        ; (no row's span known: hud_go looks at every cell)
        ld      b,3 * 3
hr_rp:  ld      (hl),$FF
        inc     hl
        djnz    hr_rp
        ret

; void field_status(uint8_t row, uint8_t col, const char *s)
_field_status_far:
        xor     a
        jr      hud_text
; void field_status_hi(...): the same, inverse
_field_status_hi_far:
        ld      a,1
hud_text:
        ld      (ht_hi),a
        ld      hl,2
        add     hl,sp
        ld      a,(hl)
        ld      (ht_row),a
        inc     hl
        ld      a,(hl)
        ld      (ht_col),a
        inc     hl
        call    word
        ld      (ht_s),de
; hud_go: the string at ht_s into HUD row ht_row from column ht_col, inverse
; if ht_hi: each cell whose character or attribute changed drawn (scr_put),
; hud_ch/hud_at kept. A cell's attribute: inverse; in the row's name span
; (field_name: nm_c, nm_n, nm_s) its seat's colour; a label's (bit 7, scr.h)
; yellow; else white. hud_ch keeps the byte with its label bit, so while the
; row's inverse and span are what they were (rp_*), a cell whose byte is the
; same is the same, and only the bytes are compared: a whole HUD that changed
; a number costs ~2K T-states, not the ~50K a cell-by-cell look took.
hud_go:
        ld      a,(ht_row)
        ld      e,a
        ld      d,0
        ; the row's span: c0, n, its attribute (inverse: the whole row's)
        ld      a,(ht_hi)
        or      a
        jr      z,hg_nm
        ld      bc,32 * 256 + 0 ; B n, C c0
        ld      a,A_HUDHI
        jr      hg_sp
hg_nm:  ld      hl,nm_n
        add     hl,de
        ld      a,(hl)
        or      a
        ld      b,a
        ld      c,a             ; (no name: 0, 0, 0)
        jr      z,hg_sp
        ld      hl,nm_c
        add     hl,de
        ld      c,(hl)
        ld      hl,nm_s
        add     hl,de
        ld      a,(hl)
        ld      hl,_seat_hue
        call    add_hl_a
        ld      a,(hl)
        or      $40
hg_sp:  ld      (hg_an),a
        ld      a,c
        ld      (hg_c0),a
        ld      a,b
        ld      (hg_n),a
        ; the same as last time? (rp_c0, rp_n, rp_an: 3 bytes a row)
        ld      hl,rp_c0
        add     hl,de
        add     hl,de
        add     hl,de
        ld      a,(hg_c0)
        cp      (hl)
        ld      (hl),a
        inc     hl
        ld      a,(hg_n)
        jr      nz,hg_n1
        cp      (hl)
hg_n1:  ld      (hl),a
        inc     hl
        ld      a,(hg_an)
        jr      nz,hg_a1
        cp      (hl)
hg_a1:  ld      (hl),a
        ld      a,0
        jr      z,hg_same
        inc     a
hg_same:
        ld      (hg_new),a      ; 1: the span changed: every cell's attribute looked at
        ; DE in hud_ch, HL the string, B the columns left, C the column
        ld      a,(ht_col)
        cp      32
        ret     nc
        ld      c,a
        neg
        add     a,32
        ld      b,a
        ld      a,e
        rrca
        rrca
        rrca                    ; row * 32
        add     a,c
        ld      e,a             ; (D 0)
        ld      hl,hud_ch
        add     hl,de
        ex      de,hl
        ld      hl,(ht_s)
        ld      a,(hg_new)
        or      a
        jr      nz,hg_all
; the bytes compared: a different one drawn
hg_l:   ld      a,(hl)
        or      a
        ret     z
        ex      de,hl
        cp      (hl)
        ex      de,hl
        call    nz,hg_put
        inc     hl
        inc     de
        inc     c
        djnz    hg_l
        ret
; the span changed: each cell's byte and attribute compared
hg_all: ld      a,(hl)
        or      a
        ret     z
        call    hg_attr         ; (A its attribute)
        push    hl
        ld      hl,96
        add     hl,de
        cp      (hl)            ; (hud_at)
        pop     hl
        jr      nz,hg_a2
        ld      a,(de)
        cp      (hl)
hg_a2:  call    nz,hg_put
        inc     hl
        inc     de
        inc     c
        djnz    hg_all
        ret

; hg_attr: A = the attribute of the byte at HL in column C (keeps BC, DE, HL)
hg_attr:
        push    bc
        ld      a,(hg_c0)
        ld      b,a
        ld      a,c
        sub     b
        ld      b,a             ; column - c0
        ld      a,(hg_n)
        ld      c,a
        ld      a,b
        cp      c               ; (carry: in the span; n 0, none)
        pop     bc
        jr      nc,ha_lb
        ld      a,(hg_an)
        ret
ha_lb:  bit     7,(hl)
        ld      a,A_HUD
        ret     z
        ld      a,A_LABEL
        ret

; hg_put: the byte at HL into the cell at DE (hud_ch; hud_at 96 on), drawn
; in column C (keeps BC, DE, HL)
hg_put: push    bc
        push    de
        push    hl
        call    hg_attr
        ld      b,a
        ld      a,(hl)
        ld      (de),a          ; (hud_ch: the byte, its label bit)
        ld      hl,96
        add     hl,de
        ld      (hl),b          ; (hud_at)
        ld      e,b
        and     $7F
        push    af
        ld      a,(ht_row)
        add     a,HUD_ROW
        ld      b,a
        pop     af
        call    scr_put         ; (A the character, B the row, C the column, E its attribute)
        pop     hl
        pop     de
        pop     bc
        ret

; void field_name(uint8_t row, uint8_t col, uint8_t n, uint8_t seat): HUD row's
; name, n cells from col, in seat's colour (field_status draws it so; the SMS's)
_field_name_far:
        ld      hl,2
        add     hl,sp
        ld      a,(hl)          ; row
        cp      3
        ret     nc
        ld      e,a
        ld      d,0
        inc     hl
        ld      a,(hl)
        push    hl
        ld      hl,nm_c
        add     hl,de
        ld      (hl),a
        pop     hl
        inc     hl
        ld      a,(hl)
        push    hl
        ld      hl,nm_n
        add     hl,de
        ld      (hl),a
        pop     hl
        inc     hl
        ld      a,(hl)
        ld      hl,nm_s
        add     hl,de
        ld      (hl),a
        ret

; void field_status_clear(void)
_field_status_clear_far:
        xor     a
        ld      (ht_hi),a
        ld      b,3
fc_l:   push    bc
        ld      a,3
        sub     b
        ld      (ht_row),a
        xor     a
        ld      (ht_col),a
        ld      hl,blank32
        ld      (ht_s),hl
        call    hud_go
        pop     bc
        djnz    fc_l
        ret
blank32:
        defm    "                                "
        defb    0

; ---- the balloon -------------------------------------------------------------

; balloon_off: its cells back to the store's
balloon_off:
        ld      a,(b_on)
        or      a
        ret     z
        xor     a
        ld      (b_on),a
        ld      a,(b_r0)
        ld      (oc_r),a
        ld      a,(b_h)
        ld      b,a
bo_r:   push    bc
        ld      a,(b_w)
        ld      b,a
        ld      a,(b_c0)
        ld      c,a
bo_c:   push    bc
        ld      a,(oc_r)
        call    cell_at
        push    hl
        ld      de,_fld_dirty
        add     hl,de
        res     1,(hl)
        pop     hl
        call    cell_dirty
        pop     bc
        inc     c
        djnz    bo_c
        ld      hl,oc_r
        inc     (hl)
        pop     bc
        djnz    bo_r
        ret

; void field_balloon(uint8_t s, const char *t, uint8_t n)
_field_balloon_far:
        call    balloon_off
        ld      hl,2
        add     hl,sp
        ld      a,(hl)
        ld      (bl_s),a
        inc     hl
        call    word
        ld      (bl_t),de
        ld      a,(hl)          ; n
        or      a
        ret     z
        cp      MAX_TALK + 1
        jr      c,bl_n
        ld      a,MAX_TALK
bl_n:   ld      (bl_n_),a
        ld      a,(bl_s)
        cp      SEATS
        ret     nc
        ld      a,(_fld_live)
        or      a
        ret     z
        ld      a,(bl_n_)       ; lines, and their length
        ld      b,1
        cp      LMAX + 1
        jr      c,bl_1
        inc     b
        inc     a
        srl     a
bl_1:   ld      (bl_len),a
        ld      a,b
        ld      (b_h),a
        ld      a,(bl_len)
        add     a,2
        ld      (b_w),a
        ld      a,(bl_s)        ; its column: the tank's x / 8 - w / 2
        ld      c,a
        call    tk_at
        inc     hl
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      a,(hl)
        ld      (bl_y),a
        ex      de,hl
        srl     h
        rr      l
        srl     h
        rr      l
        srl     h
        rr      l
        ld      a,(b_w)
        srl     a
        ld      e,a
        ld      d,0
        or      a
        sbc     hl,de
        bit     7,h
        jr      z,bl_c1
        ld      hl,0
bl_c1:  ld      a,(b_w)
        add     a,l
        cp      33
        ld      a,l
        jr      c,bl_c2
        ld      a,(b_w)
        neg
        add     a,32
bl_c2:  ld      (b_c0),a
        ld      a,(bl_y)        ; its row: the one over the tank's box
        sub     16
        jr      nc,bl_r1
        xor     a
bl_r1:  rrca
        rrca
        rrca
        and     31
        ld      b,a
        ld      a,(b_h)
        dec     a
        ld      c,a
        ld      a,b
        sub     c
        jr      nc,bl_r2
        xor     a
bl_r2:  ld      (b_r0),a
        ld      a,(bl_s)        ; its letters in the seat's colour, bright, on black
        ld      hl,_seat_hue
        call    add_hl_a
        ld      a,(hl)
        or      $40
        ld      (bl_col),a
        ld      a,1
        ld      (b_on),a
        xor     a
        ld      (bl_i),a
        ld      (oc_r),a
bl_row: xor     a
        ld      (oc_c),a
bl_cell:
        ld      a,(b_c0)        ; the cell
        ld      hl,oc_c
        add     a,(hl)
        ld      c,a
        ld      a,(b_r0)
        ld      hl,oc_r
        add     a,(hl)
        ld      b,a
        call    cell_at
        ld      de,_fld_dirty
        add     hl,de
        set     1,(hl)          ; the balloon's
        push    bc
        ld      a,(oc_c)        ; a character: columns 1 .. len, while any are left
        ld      e,' '
        or      a
        jr      z,bl_ch
        ld      b,a
        ld      a,(bl_len)
        cp      b
        jr      c,bl_ch
        ld      a,(bl_i)
        ld      b,a
        ld      a,(bl_n_)
        cp      b
        jr      z,bl_ch
        jr      c,bl_ch
        ld      hl,(bl_t)
        ld      a,b
        call    add_hl_a
        ld      e,(hl)
        ld      hl,bl_i
        inc     (hl)
bl_ch:  pop     bc
        ld      a,e
        ld      hl,bl_col
        ld      e,(hl)
        call    scr_put         ; (A the character, B the row, C the column, E its attribute)
        ld      hl,oc_c
        inc     (hl)
        ld      a,(b_w)
        cp      (hl)
        jr      nz,bl_cell
        ld      hl,oc_r
        inc     (hl)
        ld      a,(b_h)
        cp      (hl)
        jr      nz,bl_row
        ret

        SECTION bss_user
sy_top:         defs    1
sy_deep:        defs    1
sy_sky:         defs    1
sy_n:           defs    1
sy_s:           defs    2
sy_p:           defs    1
sy_q:           defs    1
sy_acc:         defs    1
sy_l7:          defs    1
sy_lv:          defs    1
sy_c4:          defs    1
sy_c3:          defs    1
sy_m3:          defs    1
sy_sc:          defs    1
sy_dc:          defs    1
sy_mc:          defs    1
sy_out:         defs    2
tanks_dirty:    defs    1
fire_on:        defs    1
fire_t:         defs    1
ft_s:           defs    1
ft_new:         defs    TD_SIZE
al_s:           defs    1
al_td:          defs    2
al_y:           defs    1
oc_set:         defs    2
oc_y:           defs    1
oc_cx0:         defs    1
oc_cx1:         defs    1
oc_r:           defs    1
oc_r1v:         defs    1
oc_c:           defs    1
ob_s:           defs    1
ht_hi:          defs    1
ht_row:         defs    1
ht_col:         defs    1
ht_s:           defs    2
hg_c0:          defs    1
hg_n:           defs    1
hg_an:          defs    1
hg_new:         defs    1
nm_c:           defs    3
nm_n:           defs    3
nm_s:           defs    3
b_on:           defs    1
b_r0:           defs    1
b_c0:           defs    1
b_w:            defs    1
b_h:            defs    1
bl_s:           defs    1
bl_t:           defs    2
bl_n_:          defs    1
bl_len:         defs    1
bl_y:           defs    1
bl_col:         defs    1
bl_i:           defs    1

        SECTION NVGAP                   ; (render.asm's note)
hud_ch:         defs    96
hud_at:         defs    96
rp_c0:          defs    3 * 3           ; each HUD row's last span: c0, n, attribute (hud_go)
