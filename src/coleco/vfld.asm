; vfld.asm -- the ColecoVision field: the VRAM picture is the model.
;
; A "run" is 8 pixels of one cell line: a pattern byte at P = (y >> 3) << 8 |
; (x & F8) | (y & 7) and a colour byte at P + 2000h (Graphics II, identity
; name table). tools/coleco/vcodec.py is the reference: each pixel is SKY,
; DIRT or FX (fire), and the bytes alone say which, given the line's colours
; s (sky), d (dirt), t (star ink, star sky only):
;
;   fg == d, bg == s     dirt bits: bit 1 = DIRT, bit 0 = SKY
;   fg == t, bg == s     star bits: every pixel SKY
;   fg in A (15 11 10)   fire + one other: bit 1 = FX, bit 0 = SKY (bg s) / DIRT (bg d)
;   fg in B (6 13 9 8)   fire + sky + dirt: bit 1 = FX, bit 0 = the majority (bg);
;                        the dirt pixels are CELL3's byte (a hash table in VRAM)
;
; A run decodes to two masks (F fire, D dirt, never both); an operation changes
; the masks; the run is encoded back (written only when it changed). Every VDP
; access keeps 29 T (8 us) from the one before (`call vd` is 27 T): colrun's
; guard counts any that doesn't. The player's interface is the Adam's:
; fx, fy (words), fv, fold -> fld_plot, fld_swap, fld_get.

        defc    VDP_DATA = $BE
        defc    VDP_CTRL = $BF
        defc    C3BASE = $3800          ; 128 slots x 3 bytes (key lo, key hi, dirt byte)
        defc    PX_SKY = 1
        defc    PX_DIRT = 2
        defc    PX_FX = 3

        PUBLIC  fld_plot, fld_swap, fld_get, fld_clear, fld_setup, vd
        PUBLIC  fx, fy, fv, fold, sy_kind, c3_lossy

        defc    RAMB = $7000
        defc    fx = RAMB + 0           ; word
        defc    fy = RAMB + 2           ; word
        defc    fv = RAMB + 4
        defc    fold = RAMB + 5         ; 0: any, else only where the pixel is this
        defc    sy_kind = RAMB + 6      ; the sky (0-7, as field.asm's SKY_*)
        defc    sy_msel = RAMB + 7      ; q column: 0 m=2, 1 m=4, 2 m=8
        defc    sy_d0 = RAMB + 8        ; the dirt palette: bright, dark
        defc    sy_d1 = RAMB + 9
        defc    sy_cy = RAMB + 10       ; the line sty last did (FF: none)
        defc    sy_s = RAMB + 11
        defc    sy_d = RAMB + 12
        defc    sy_t = RAMB + 13        ; 0: no stars on this sky
        defc    sy_fa = RAMB + 14
        defc    sy_fb = RAMB + 15
        defc    sy_sp = RAMB + 16       ; word: the sky's row in skies
        defc    r_pat = RAMB + 18
        defc    r_col = RAMB + 19
        defc    r_f = RAMB + 20
        defc    r_d = RAMB + 21
        defc    was3 = RAMB + 22
        defc    c3_lossy = RAMB + 23    ; word
        defc    a_m = RAMB + 25
        defc    a_adr = RAMB + 26       ; word
        defc    e_nd = RAMB + 28
        defc    e_ns = RAMB + 29
        defc    c3_kl = RAMB + 30
        defc    c3_kh = RAMB + 31
        defc    c3_s = RAMB + 32
        defc    c3_free = RAMB + 33
        defc    c3_n = RAMB + 34
        defc    c3_slot = RAMB + 35
        defc    e_adr = RAMB + 36       ; word

; ---- the round's look (as field.asm: skies, dirts) -----------------------------
skies:  defb    2, 5, 5, 0, 0, 0                ; plain
        defb    3, 4, 5, 7, 0, 0                ; gradient
        defb    2, 1, 1, 0, 0, 0                ; stars
        defb    3, 1, 4, 14, 0, 0               ; storm
        defb    5, 4, 13, 8, 9, 10              ; sunset
        defb    2, 1, 6, 0, 0, 0                ; cavern
        defb    2, 1, 1, 0, 0, 0                ; black
        defb    3, 4, 5, 7, 0, 0                ; random
dirts:  defb    10, 6, 2, 12, 14, 1, 8, 6, 11, 10, 5, 4, 13, 4, 11, 8
fire_a: defb    15, 11, 10, 0
fire_b: defb    6, 13, 9, 8, 0

        INCLUDE "styles.inc"

; vd: a 27 T pause (the call and return), between two VDP accesses
vd:     ret

; fld_setup: A = sky (0-7), B = dirt palette (0-7)
fld_setup:
        ld      (sy_kind),a
        ld      c,a
        add     a,a
        add     a,a
        add     a,c
        add     a,c                     ; * 6
        ld      l,a
        ld      h,0
        ld      de,skies
        add     hl,de
        ld      (sy_sp),hl
        ld      a,(hl)                  ; n colours: m = 2 (n - 1): 2, 4 or 8
        cp      2
        ld      c,0
        jr      z,fs_m
        inc     c
        cp      3
        jr      z,fs_m
        inc     c
fs_m:   ld      a,c
        ld      (sy_msel),a
        ld      a,b
        and     7
        add     a,a
        ld      l,a
        ld      h,0
        ld      de,dirts
        add     hl,de
        ld      a,(hl)
        ld      (sy_d0),a
        inc     hl
        ld      a,(hl)
        ld      (sy_d1),a
        ld      a,$FF
        ld      (sy_cy),a
        ret

; sty: A = line y (0-167): the line's s, d, t, fa, fb in RAM (cached by y)
sty:    ld      hl,sy_cy
        cp      (hl)
        ret     z
        ld      (hl),a
        ld      l,a
        ld      h,0
        add     hl,hl
        ld      de,line_tab
        add     hl,de
        ld      b,(hl)                  ; b0 = q2 | q4 << 4
        inc     hl
        ld      c,(hl)                  ; b1 = q8 | dlev << 4 | gry << 5
        ld      a,(sy_msel)
        or      a
        jr      z,sy_m2
        dec     a
        jr      z,sy_m4
        ld      a,c
        and     $0F
        jr      sy_q
sy_m4:  ld      a,b
        rrca
        rrca
        rrca
        rrca
        and     $0F
        jr      sy_q
sy_m2:  ld      a,b
        and     $0F
sy_q:   inc     a                       ; the colour: row[1 + (q + 1) / 2]
        srl     a
        inc     a
        ld      hl,(sy_sp)
        ld      e,a
        ld      d,0
        add     hl,de
        ld      a,(hl)
        ld      (sy_s),a
        ld      a,c                     ; the dirt: d0 above the deep level, d1 below
        and     $10
        ld      a,(sy_d0)
        jr      z,sy_dd
        ld      a,(sy_d1)
sy_dd:  ld      b,a
        ld      a,(sy_s)
        cp      b
        jr      nz,sy_dok
        ld      a,(sy_d0)               ; = the sky's: the palette's other colour
        cp      b
        jr      nz,sy_dx
        ld      a,(sy_d1)
sy_dx:  ld      b,a
        ld      a,(sy_s)
        cp      b
        jr      nz,sy_dok
        ld      b,14                    ; both the sky's: grey, or gold on grey
        cp      14
        jr      nz,sy_dok
        ld      b,10
sy_dok: ld      a,b
        ld      (sy_d),a
        xor     a
        ld      (sy_t),a
        ld      a,(sy_kind)
        cp      2
        jr      nz,sy_nt
        ld      a,c                     ; the stars' ink: white, grey a line in three,
        and     $20                     ; never the dirt's colour
        ld      a,15
        jr      z,sy_tw
        ld      a,14
sy_tw:  ld      b,a
        ld      a,(sy_d)
        cp      b
        ld      a,b
        jr      nz,sy_tok
        xor     1
sy_tok: ld      (sy_t),a
sy_nt:  ld      hl,fire_a
        call    pick
        ld      (sy_fa),a
        ld      hl,fire_b
        call    pick
        ld      (sy_fb),a
        ret

; pick: the first colour of the list at HL that is not s, d or t
pick:   ld      a,(hl)
        or      a
        ret     z
        ld      b,a
        ld      a,(sy_s)
        cp      b
        jr      z,pk_n
        ld      a,(sy_d)
        cp      b
        jr      z,pk_n
        ld      a,(sy_t)
        cp      b
        jr      z,pk_n
        ld      a,b
        ret
pk_n:   inc     hl
        jr      pick

; ---- VRAM runs ---------------------------------------------------------------
; run_rd: HL = pattern address -> D = pattern, E = colour
run_rd: push    hl
        call    vd
        ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        out     (VDP_CTRL),a
        call    vd
        in      a,(VDP_DATA)
        ld      d,a
        call    vd
        pop     hl
        ld      a,h
        add     a,$20
        ld      h,a
        ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        out     (VDP_CTRL),a
        call    vd
        in      a,(VDP_DATA)
        ld      e,a
        ret

; run_wr: HL = pattern address, D = pattern, E = colour
run_wr: call    vd
        ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        or      $40
        out     (VDP_CTRL),a
        ld      a,d
        out     (VDP_DATA),a
        call    vd
        ld      a,h
        add     a,$20
        or      $40
        ld      h,a
        ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        out     (VDP_CTRL),a
        ld      a,e
        out     (VDP_DATA),a
        ret

; vrd3: HL = VRAM address -> B, C, A = its three bytes
vrd3:   call    vd
        ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        out     (VDP_CTRL),a
        call    vd
        in      a,(VDP_DATA)
        ld      b,a
        call    vd
        in      a,(VDP_DATA)
        ld      c,a
        call    vd
        in      a,(VDP_DATA)
        ret

; vwr3: HL = VRAM address, B, C, E = the three bytes
vwr3:   call    vd
        ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        or      $40
        out     (VDP_CTRL),a
        ld      a,b
        out     (VDP_DATA),a
        call    vd
        ld      a,c
        out     (VDP_DATA),a
        call    vd
        ld      a,e
        out     (VDP_DATA),a
        ret

; ---- CELL3: the sky+dirt+fire runs' dirt bytes, a hash table in VRAM ---------
; c3_addr: A = slot -> HL = its address
c3_addr:
        ld      l,a
        ld      h,0
        ld      e,a
        ld      d,0
        add     hl,hl
        add     hl,de
        ld      de,C3BASE
        add     hl,de
        ret

; c3_look: HL = key (a run's pattern address). Carry set: found, A = the dirt
; byte, c3_slot its slot. Else c3_free = a slot to insert in (FF: none).
c3_look:
        ld      a,l
        ld      (c3_kl),a
        ld      a,h
        ld      (c3_kh),a
        ld      b,a                     ; the slot: (lo * 9 + hi * 37) & 127 (clusters
        add     a,a                     ; of runs, a fireball's, spread out)
        add     a,a
        ld      c,a                     ; hi * 4
        add     a,a
        add     a,a
        add     a,a                     ; hi * 32
        add     a,c
        add     a,b                     ; hi * 37
        ld      b,a
        ld      a,l
        add     a,a
        add     a,a
        add     a,a
        add     a,l                     ; lo * 9
        add     a,b
        and     $7F
        ld      (c3_s),a
        ld      a,$FF
        ld      (c3_free),a
        ld      a,32
        ld      (c3_n),a
cl_lp:  ld      a,(c3_s)
        call    c3_addr
        call    vrd3
        ld      d,a
        ld      a,b
        and     c
        cp      $FF
        jr      nz,cl_nt
        ld      a,(c3_free)             ; empty: not found; insert in the first
        cp      $FF                     ; tombstone seen, else here
        jr      nz,cl_nf
        ld      a,(c3_s)
        ld      (c3_free),a
cl_nf:  or      a
        ret
cl_nt:  ld      a,b
        cp      $FE
        jr      nz,cl_key
        ld      a,c
        cp      $FF
        jr      nz,cl_key
        ld      a,(c3_free)
        cp      $FF
        jr      nz,cl_next
        ld      a,(c3_s)
        ld      (c3_free),a
        jr      cl_next
cl_key: ld      a,(c3_kl)
        cp      b
        jr      nz,cl_next
        ld      a,(c3_kh)
        cp      c
        jr      nz,cl_next
        ld      a,(c3_s)
        ld      (c3_slot),a
        ld      a,d
        scf
        ret
cl_next:
        ld      a,(c3_s)
        inc     a
        and     $7F
        ld      (c3_s),a
        ld      hl,c3_n
        dec     (hl)
        jr      nz,cl_lp
        or      a
        ret

; c3_get: HL = key -> A = the dirt byte (0 if none)
c3_get: call    c3_look
        ret     c
        xor     a
        ret

; c3_put: HL = key, A = dirt byte
c3_put: push    af
        call    c3_look
        jr      c,cp_at
        ld      a,(c3_free)
        cp      $FF
        jr      nz,cp_ins
        pop     af                      ; full: counted, the run stays lossy
        ld      hl,(c3_lossy)
        inc     hl
        ld      (c3_lossy),hl
        ret
cp_ins: ld      (c3_slot),a
cp_at:  ld      a,(c3_slot)
        call    c3_addr
        ld      a,(c3_kl)
        ld      b,a
        ld      a,(c3_kh)
        ld      c,a
        pop     af
        ld      e,a
        jp      vwr3

; c3_del: HL = key
c3_del: call    c3_look
        ret     nc
        ld      a,(c3_slot)
        call    c3_addr
        ld      b,$FE
        ld      c,$FF
        ld      e,0
        jp      vwr3

; ---- decode / encode ---------------------------------------------------------
; run_dec: HL = pattern address, styles loaded -> B = F (fire), C = D (dirt)
run_dec:
        push    hl
        call    run_rd
        ld      a,d
        ld      (r_pat),a
        ld      a,e
        ld      (r_col),a
        xor     a
        ld      (was3),a
        ld      a,e
        and     $0F
        ld      c,a                     ; bg
        ld      a,e
        rrca
        rrca
        rrca
        rrca
        and     $0F
        ld      b,a                     ; fg
        ld      a,(sy_d)
        cp      b
        jr      nz,rd_n1
        ld      a,(sy_s)
        cp      c
        jr      nz,rd_n1
        pop     hl                      ; dirt bits
        ld      b,0
        ld      c,d
        ret
rd_n1:  ld      a,(sy_t)
        or      a
        jr      z,rd_n2
        cp      b
        jr      nz,rd_n2
        ld      a,(sy_s)
        cp      c
        jr      nz,rd_n2
        pop     hl                      ; star bits: all sky
        ld      bc,0
        ret
rd_n2:  ld      a,b
        cp      15
        jr      z,rd_a
        cp      11
        jr      z,rd_a
        cp      10
        jr      nz,rd_n3
rd_a:   pop     hl                      ; fire + one other
        ld      a,(sy_s)
        cp      c
        ld      b,d
        ld      c,0
        ret     z
        ld      a,d
        cpl
        ld      c,a
        ret
rd_n3:  ld      a,b
        cp      6
        jr      z,rd_b
        cp      13
        jr      z,rd_b
        cp      9
        jr      z,rd_b
        cp      8
        jr      z,rd_b
        pop     hl                      ; not an encoding: sky
        ld      bc,0
        ret
rd_b:   ld      a,1
        ld      (was3),a
        pop     hl
        call    c3_get
        ld      c,a
        ld      a,(r_pat)
        ld      b,a
        cpl
        and     c
        ld      c,a                     ; the dirt of the pixels that are not fire
        ret

; pop8: A = a byte -> A = its set bits (clobbers B, D)
pop8:   ld      d,0
        ld      b,8
p8:     rrca
        jr      nc,p8n
        inc     d
p8n:    djnz    p8
        ld      a,d
        ret

; run_enc: HL = pattern address, B = F, C = D (no pixel in both); styles loaded
run_enc:
        ld      (e_adr),hl
        ld      a,b
        ld      (r_f),a
        ld      a,c
        ld      (r_d),a
        ld      a,b
        or      a
        jr      nz,en_fire
        ld      a,(sy_d)                ; no fire: dirt bits, d on s
        rlca
        rlca
        rlca
        rlca
        ld      hl,sy_s
        or      (hl)
        ld      e,a
        ld      a,(r_d)
        ld      d,a
        jr      en_off
en_fire:
        ld      a,(r_d)
        ld      (e_nd),a
        ld      c,a
        ld      a,(r_f)
        or      c
        cpl
        ld      (e_ns),a
        ld      a,c
        or      a
        jr      nz,en_f2
        ld      a,(sy_s)                ; fire + sky
        jr      en_fa
en_f2:  ld      a,(e_ns)
        or      a
        jr      nz,en_3
        ld      a,(sy_d)                ; fire + dirt
en_fa:  ld      c,a
        ld      a,(sy_fa)
        rlca
        rlca
        rlca
        rlca
        or      c
        ld      e,a
        ld      a,(r_f)
        ld      d,a
        jr      en_off
en_3:   ld      a,(e_ns)                ; sky + dirt + fire: the majority is the bg
        call    pop8
        ld      c,a
        ld      a,(e_nd)
        call    pop8
        ld      b,a
        ld      a,c
        cp      b
        ld      a,(sy_s)
        jr      nc,en_3b
        ld      a,(sy_d)
en_3b:  ld      c,a
        ld      a,(sy_fb)
        rlca
        rlca
        rlca
        rlca
        or      c
        ld      e,a
        ld      a,(r_f)
        ld      d,a
        push    de
        ld      hl,(e_adr)
        ld      a,(e_nd)
        call    c3_put
        pop     de
        jr      en_wr
en_off: ld      a,(was3)
        or      a
        jr      z,en_wr
        push    de
        ld      hl,(e_adr)
        call    c3_del
        pop     de
en_wr:  ld      a,(r_pat)
        cp      d
        jr      nz,en_w
        ld      a,(r_col)
        cp      e
        ret     z
en_w:   ld      hl,(e_adr)
        jp      run_wr

; ---- the player's primitives -------------------------------------------------
; pix_addr: (fx, fy) in the field -> HL = its run's address, A = its pixel's mask
pix_addr:
        ld      a,(fy)
        ld      b,a
        and     7
        ld      c,a
        ld      a,b
        rrca
        rrca
        rrca
        and     $1F
        ld      h,a
        ld      a,(fx)
        ld      b,a
        and     $F8
        or      c
        ld      l,a
        ld      a,b
        and     7
        ld      b,a
        ld      a,$80
        inc     b
        jr      pa_s
pa_l:   srl     a
pa_s:   djnz    pa_l
        ret

; off_field: Z clear when (fx, fy) is off the 256 x 168 field
off_field:
        ld      a,(fx+1)
        ld      b,a
        ld      a,(fy+1)
        or      b
        ret     nz
        ld      a,(fy)
        cp      168
        jr      nc,of_off
        xor     a
        ret
of_off: or      1
        ret

; run_apply: HL = run address, A = pixel mask: change the pixels that are fold
; (any when 0) to fv
run_apply:
        ld      (a_m),a
        ld      (a_adr),hl
        ld      a,(fy)
        call    sty
        ld      hl,(a_adr)
        call    run_dec
        ld      a,(fold)
        or      a
        jr      z,ra_all
        dec     a
        jr      z,ra_sky
        dec     a
        jr      z,ra_dirt
        ld      a,b
        jr      ra_sel
ra_dirt:
        ld      a,c
        jr      ra_sel
ra_sky: ld      a,b
        or      c
        cpl
        jr      ra_sel
ra_all: ld      a,$FF
ra_sel: ld      hl,a_m
        and     (hl)
        ld      d,a
        cpl
        ld      e,a
        ld      a,b
        and     e
        ld      b,a
        ld      a,c
        and     e
        ld      c,a
        ld      a,(fv)
        cp      PX_FX
        jr      nz,ra_nf
        ld      a,b
        or      d
        ld      b,a
        jr      ra_enc
ra_nf:  cp      PX_DIRT
        jr      nz,ra_enc
        ld      a,c
        or      d
        ld      c,a
ra_enc: ld      hl,(a_adr)
        jp      run_enc

; fld_plot: write fv at (fx, fy); fld_swap: only where the pixel is fold
fld_plot:
        xor     a
        ld      (fold),a
fld_swap:
        call    off_field
        ret     nz
        call    pix_addr
        jp      run_apply

; fld_get: A = the pixel at (fx, fy) (SKY off the field)
fld_get:
        call    off_field
        ld      a,PX_SKY
        ret     nz
        call    pix_addr
        ld      (a_m),a
        ld      (a_adr),hl
        ld      a,(fy)
        call    sty
        ld      hl,(a_adr)
        call    run_dec
        ld      a,(a_m)
        ld      d,a
        and     b
        ld      a,PX_FX
        ret     nz
        ld      a,d
        and     c
        ld      a,PX_DIRT
        ret     nz
        ld      a,PX_SKY
        ret

; fld_clear: the whole field sky (and CELL3 empty); the display should be blanked
fld_clear:
        ld      hl,C3BASE               ; CELL3: 384 bytes of FF
        call    vd
        ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        or      $40
        out     (VDP_CTRL),a
        ld      de,384
fc_c3:  ld      a,$FF
        out     (VDP_DATA),a
        call    vd
        dec     de
        ld      a,d
        or      e
        jr      nz,fc_c3
        xor     a
        ld      (c3_lossy),a
        ld      (c3_lossy+1),a
        xor     a                       ; each line: the sky's colour pair, every pattern 0
        ld      (fy),a
fc_y:   ld      a,$FF
        ld      (sy_cy),a
        ld      a,(fy)
        call    sty
        ld      a,(sy_d)
        rlca
        rlca
        rlca
        rlca
        ld      hl,sy_s
        or      (hl)
        ld      e,a
        ld      d,0
        ld      b,0
fc_x:   ld      a,b
        rlca
        rlca
        rlca
        ld      l,a
        ld      a,(fy)
        and     7
        or      l
        ld      l,a
        ld      a,(fy)
        rrca
        rrca
        rrca
        and     $1F
        ld      h,a
        call    run_wr
        inc     b
        ld      a,b
        cp      32
        jr      nz,fc_x
        ld      hl,fy
        inc     (hl)
        ld      a,(hl)
        cp      168
        jr      nz,fc_y
        ret
