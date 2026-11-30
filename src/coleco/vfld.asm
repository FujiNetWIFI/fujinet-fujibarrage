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
        PUBLIC  fx, fy, fv, fold, sy_kind, c3_lossy, fx1, ex, ey, erx, ery, emode, fent, fncols
        PUBLIC  fld_ellipse, fld_cols, c3_sweep, fire_rows_clear

        IFNDEF  RAMB
        defc    RAMB = $7000            ; (the client allocates its own: barrage.asm)
        ENDIF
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
        defc    sy_ps = RAMB + $3A      ; the (s, d, t) the fire colours were picked for
        defc    sy_pd = RAMB + $3B
        defc    sy_pt = RAMB + $3C
        defc    el_rem = RAMB + $50
        defc    el_dy = RAMB + $51
        defc    el_i = RAMB + $52
        defc    el_hw = RAMB + $53      ; word
        defc    ex = RAMB + $55         ; word: the ellipse's centre
        defc    ey = RAMB + $57
        defc    erx = RAMB + $59
        defc    ery = RAMB + $5A
        defc    emode = RAMB + $5B      ; 0 every pixel, 1 sky only, 2 fire becomes sky
        defc    fx1 = RAMB + $5C        ; word: a span's last column
        defc    vs_cx = RAMB + $5E
        defc    vs_cx0 = RAMB + $5F
        defc    vs_cx1 = RAMB + $60
        defc    vs_m0 = RAMB + $61
        defc    vs_m1 = RAMB + $62
        defc    vs_hi = RAMB + $63
        defc    vs_ly = RAMB + $64
        defc    fent = RAMB + $65       ; word: the TERRAIN entries
        defc    fncols = RAMB + $67
        defc    g_k = RAMB + $68
        defc    g_bit = RAMB + $69
        defc    g_mask = RAMB + $6A
        defc    g_cur = RAMB + $6B
        defc    r_cur = RAMB + $6C
        defc    r_cnt = RAMB + $6D
        defc    sp_d = RAMB + $6E
        defc    vr_cx = RAMB + $6F
        defc    c3_stale = RAMB + $70   ; a blind write may have left a dead CELL3 entry
        defc    sw_s = RAMB + $71
        defc    sw_ne = RAMB + $72
        defc    sy_key = RAMB + $73     ; the (colour index, dirt level, star ink) of the last line
        defc    vs_sk = RAMB + $74      ; the line's plain colour: dirt on sky
        defc    vs_bd = RAMB + $75      ; a whole run of fv: its pattern and colour
        defc    vs_bc = RAMB + $76
        defc    vs_end = RAMB + $77
        defc    sy_kp = RAMB + $78      ; word: key_tab's column for the sky's m
        defc    sy_col = RAMB + $7A     ; the line's plain colour: dirt on sky
        defc    vr_cx8 = RAMB + $7B
        defc    sy_ckey = RAMB + $7C    ; col_of's cache: the key of its line and its colour
        defc    sy_ccol = RAMB + $7D
        defc    cb_y = RAMB + $7E
        defc    cb_fire = RAMB + $7F
        defc    fr_rows = RAMB + $80    ; 3 bytes: the cell rows where fire may have been drawn
        defc    cb_buf = RAMB + $90     ; 8 bytes: a cell's pattern bytes
        defc    cb_adr = RAMB + $98     ; word
        defc    its = RAMB + $A0        ; 8 column iterators of I_SIZE (48 bytes)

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

; vd: a 27 T pause (the call and return), between two VDP accesses. vlock / vfree: the VDP
; locked against the frame interrupt around a primitive's address-and-data sequence. The
; client (VDEF) has the real ones; the spike and the harness have no interrupt.
        IFNDEF  VDEF
vd:     ret
vlock:  ret
vfree:  ret
        ENDIF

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
        ld      hl,0                    ; sy_kp = key_tab + 168 * msel (B, the dirt palette, kept)
        or      a
        jr      z,fs_k
        ld      de,168
fs_kl:  add     hl,de
        dec     c
        jr      nz,fs_kl
fs_k:   ld      de,key_tab
        add     hl,de
        ld      (sy_kp),hl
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
        ld      (sy_ps),a
        ld      (sy_key),a
        ld      (sy_ckey),a
        ret

; sty: A = line y (0-167): the line's s, d, t, fa, fb in RAM (cached by y)
sty:    ld      hl,sy_cy
        cp      (hl)
        ret     z
        ld      (hl),a
        ld      e,a                     ; the line's key from key_tab: the same as the last line's?
        ld      d,0
        ld      hl,(sy_kp)
        add     hl,de
        ld      a,(hl)
        ld      hl,sy_key
        cp      (hl)
        ret     z
        ld      (hl),a
        ld      a,(sy_cy)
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
        rlca                            ; the plain colour: dirt on sky
        rlca
        rlca
        rlca
        ld      hl,sy_s
        or      (hl)
        ld      (sy_col),a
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
sy_nt:  ld      a,(sy_s)                ; the fire colours depend on (s, d, t) alone
        ld      hl,sy_ps
        cp      (hl)
        jr      nz,sy_pk
        ld      a,(sy_d)
        inc     hl
        cp      (hl)
        jr      nz,sy_pk
        ld      a,(sy_t)
        inc     hl
        cp      (hl)
        ret     z
sy_pk:  ld      a,(sy_s)
        ld      (sy_ps),a
        ld      a,(sy_d)
        ld      (sy_pd),a
        ld      a,(sy_t)
        ld      (sy_pt),a
        ld      hl,fire_a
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

; ---- the primitives, locked: each VDP address-and-data sequence is one lock -----------
run_rd: call    vlock
        call    run_rd0
        call    vd
        jp      vfree
run_wr: call    vlock
        call    run_wr0
        call    vd
        jp      vfree
vrd1:   call    vlock
        call    vrd10
        call    vd
        jp      vfree
vwr1:   call    vlock
        call    vwr10
        call    vd
        jp      vfree
vrd3:   call    vlock
        call    vrd30
        call    vd
        jp      vfree
vwr3:   call    vlock
        call    vwr30
        call    vd
        jp      vfree
cell_blind:
        call    vlock
        call    cell_blind0
        call    vd
        jp      vfree
cell_part:
        call    vlock
        call    cell_part0
        call    vd
        jp      vfree
; run_rd: HL = pattern address -> D = pattern, E = colour
run_rd0: push    hl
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
run_wr0: call    vd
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
vrd30:   call    vd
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

; vwr1: HL = VRAM address, A = the byte
vwr10:   ld      c,a
        call    vd
        ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        or      $40
        out     (VDP_CTRL),a
        ld      a,c
        out     (VDP_DATA),a
        ret

; vwr3: HL = VRAM address, B, C, E = the three bytes
vwr30:   call    vd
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
pop8:   ld      e,a
        ld      d,0
        ld      hl,pop_tab
        add     hl,de
        ld      a,(hl)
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
en_wr:  ld      a,(r_pat)               ; only the byte that changed is written
        cp      d
        jr      z,en_pc
        push    de
        ld      hl,(e_adr)
        ld      a,d
        call    vwr1
        pop     de
en_pc:  ld      a,(r_col)
        cp      e
        ret     z
        ld      hl,(e_adr)
        ld      a,h
        add     a,$20
        ld      h,a
        ld      a,e
        jp      vwr1

; rcls: HL = pattern address -> A = the run's class from its colour byte alone: 0 dirt
; bits, 1 star bits, 2 fire, 3 other (HL kept)
rcls:   push    hl
        ld      a,h
        add     a,$20
        ld      h,a
        call    vrd1
        pop     hl
        ld      e,a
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
        jr      nz,rcl_1
        ld      a,(sy_s)
        cp      c
        jr      nz,rcl_1
        xor     a
        ret
rcl_1:  ld      a,(sy_t)
        or      a
        jr      z,rcl_2
        cp      b
        jr      nz,rcl_2
        ld      a,(sy_s)
        cp      c
        jr      nz,rcl_2
        ld      a,1
        ret
rcl_2:  ld      a,b
        cp      15
        jr      z,rcl_f
        cp      11
        jr      z,rcl_f
        cp      10
        jr      z,rcl_f
        cp      6
        jr      z,rcl_f
        cp      13
        jr      z,rcl_f
        cp      9
        jr      z,rcl_f
        cp      8
        jr      z,rcl_f
        ld      a,3
        ret
rcl_f:  ld      a,2
        ret

; ---- the player's primitives -------------------------------------------------
; pix_addr: (fx, fy) in the field -> HL = its run's address, A = its pixel's mask
pix_addr:
        ld      a,(fx)
        ld      b,a
        and     7
        ld      e,a
        ld      d,0
        ld      hl,bit8
        add     hl,de
        ld      c,(hl)                  ; the pixel's mask
        ld      a,(fy)
        ld      d,a
        and     7
        ld      e,a
        ld      a,b
        and     $F8
        or      e
        ld      l,a
        ld      a,d
        rrca
        rrca
        rrca
        and     $1F
        ld      h,a
        ld      a,c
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
        ld      a,(fold)                ; fast paths: the colour byte (and the pattern) alone
        cp      PX_FX
        jr      nz,ra_f1
        ld      a,(fv)                  ; fire to sky: nothing to do where there is no fire
        cp      PX_SKY
        jr      nz,ra_gen
        ld      hl,(a_adr)
        call    rcls
        cp      2
        ret     c
        jr      ra_gen
ra_f1:  cp      PX_SKY                  ; sky to fv over a whole run: pure dirt stays,
        jr      nz,ra_gen               ; pure sky is written blind
        ld      a,(a_m)
        cp      $FF
        jr      nz,ra_gen
        ld      hl,(a_adr)
        call    rcls
        cp      2
        jr      nc,ra_gen
        ld      hl,(a_adr)
        call    vrd1
        or      a
        jr      nz,ra_pd
        ld      a,(fv)
        cp      PX_SKY
        ret     z
        ld      hl,(a_adr)
        jp      blind_run
ra_pd:  cp      $FF
        ret     z
ra_gen: ld      hl,(a_adr)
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
        ld      a,(fv)
        cp      PX_FX
        jr      nz,fp_nf
        ld      a,(fy)
        call    fr_mark
fp_nf:  call    pix_addr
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
        call    fire_rows_clear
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

; ---- spans: a line's run of pixels --------------------------------------------
lmask:  defb    $FF, $7F, $3F, $1F, $0F, $07, $03, $01
rmask:  defb    $80, $C0, $E0, $F0, $F8, $FC, $FE, $FF
bit8:   defb    $80, $40, $20, $10, $08, $04, $02, $01

; blind_run: HL = a run's address: the whole run becomes fv (no read: a stale
; CELL3 entry for the run, if it was 3-state, is harmless and swept later)
blind_run:
        push    hl
        ld      a,(sy_d)
        rlca
        rlca
        rlca
        rlca
        ld      hl,sy_s
        or      (hl)
        ld      e,a
        ld      d,0
        ld      a,(fv)
        cp      PX_SKY
        jr      z,br_w
        ld      d,$FF
        cp      PX_DIRT
        jr      z,br_w
        ld      a,(sy_fa)
        rlca
        rlca
        rlca
        rlca
        ld      hl,sy_s
        or      (hl)
        ld      e,a
br_w:   ld      a,1
        ld      (c3_stale),a
        pop     hl
        jp      run_wr

; vspan: line fy, columns fx..fx1 (clipped to the field): the pixels that are
; fold (any when 0) become fv. The whole cells in the middle have their own
; loops; the ends (a partial mask) go through the run codec.
vspan:  ld      a,(fy+1)
        or      a
        ret     nz
        ld      a,(fy)
        cp      168
        ret     nc
        ld      a,(fx+1)
        bit     7,a
        jr      z,vs_p0
        ld      b,0
        jr      vs_x1c
vs_p0:  or      a
        ret     nz
        ld      a,(fx)
        ld      b,a
vs_x1c: ld      a,(fx1+1)
        bit     7,a
        ret     nz
        or      a
        ld      c,255
        jr      nz,vs_hv
        ld      a,(fx1)
        ld      c,a
vs_hv:  ld      a,c
        cp      b
        ret     c
        ld      a,b
        rrca
        rrca
        rrca
        and     $1F
        ld      (vs_cx0),a
        ld      a,c
        rrca
        rrca
        rrca
        and     $1F
        ld      (vs_cx1),a
        ld      a,b
        and     7
        ld      e,a
        ld      d,0
        ld      hl,lmask
        add     hl,de
        ld      a,(hl)
        ld      (vs_m0),a
        ld      a,c
        and     7
        ld      e,a
        ld      hl,rmask
        add     hl,de
        ld      a,(hl)
        ld      (vs_m1),a
        ld      a,(fy)
        ld      b,a
        and     7
        ld      (vs_ly),a
        ld      a,b
        rrca
        rrca
        rrca
        and     $1F
        ld      (vs_hi),a
        ld      a,b
        ld      a,(fv)                  ; fire may be drawn in this row
        cp      PX_FX
        jr      nz,vs_nfm
        ld      a,(fy)
        call    fr_mark
vs_nfm: ld      a,(fy)
        call    sty
        ld      a,(sy_d)                ; the span's constants
        rlca
        rlca
        rlca
        rlca
        ld      hl,sy_s
        or      (hl)
        ld      (vs_sk),a
        ld      e,a
        ld      d,0
        ld      a,(fv)
        cp      PX_SKY
        jr      z,vs_fc
        ld      d,$FF
        cp      PX_DIRT
        jr      z,vs_fc
        ld      a,(sy_fa)
        rlca
        rlca
        rlca
        rlca
        ld      hl,sy_s
        or      (hl)
        ld      e,a
vs_fc:  ld      a,d
        ld      (vs_bd),a
        ld      a,e
        ld      (vs_bc),a
        ld      a,(vs_cx0)
        ld      b,a
        ld      a,(vs_cx1)
        cp      b
        jr      nz,vs_mul
        ld      a,(vs_m0)               ; one cell
        ld      hl,vs_m1
        and     (hl)
        ld      c,a
        ld      a,b
        jp      cell_mask
vs_mul: ld      a,(vs_m0)
        cp      $FF
        jr      z,vs_mid
        ld      c,a                     ; a partial first cell
        ld      a,b
        call    cell_mask
        ld      hl,vs_cx0
        inc     (hl)
vs_mid: ld      a,(vs_m1)
        cp      $FF
        ld      a,(vs_cx1)
        jr      z,vs_ei
        dec     a
vs_ei:  ld      (vs_end),a
        ld      hl,vs_cx0
        cp      (hl)
        jr      c,vs_last
        ld      a,(hl)
        ld      (vs_cx),a
        ld      a,(fold)
        or      a
        jr      z,vs_f0
        cp      PX_SKY
        jr      z,vs_f1
        cp      PX_FX
        jr      nz,vs_fg
        ld      a,(fv)
        cp      PX_SKY
        jr      z,vs_f2
vs_fg:  call    full_gen
        jr      vs_last
vs_f0:  call    full_blind
        jr      vs_last
vs_f1:  call    full_sky
        jr      vs_last
vs_f2:  call    full_fire
vs_last:
        ld      a,(vs_m1)
        cp      $FF
        ret     z
        ld      c,a
        ld      a,(vs_cx1)
        ld      hl,vs_cx0
        cp      (hl)
        ret     c                       ; (the last cell was the first, done)
        jr      cell_mask

; cell_mask: A = the cell column, C = the pixel mask: line fy's run. A plain run (dirt
; bits) is changed by its pattern byte alone; the rest goes through the codec.
cell_mask:
        rlca
        rlca
        rlca
        ld      hl,vs_ly
        or      (hl)
        ld      l,a
        ld      a,(vs_hi)
        ld      h,a
        ld      a,h                     ; the colour byte: a plain run's is vs_sk
        add     a,$20
        ld      h,a
        call    vrd1
        ld      d,a
        ld      a,h
        sub     $20
        ld      h,a
        ld      a,(fold)
        cp      PX_FX
        jr      nz,cm_1
        ld      a,(fv)                  ; fire to sky: a plain run has none
        cp      PX_SKY
        jr      nz,cm_gen
        ld      a,(vs_sk)
        cp      d
        ret     z
        jr      cm_gen
cm_1:   ld      a,(vs_sk)
        cp      d
        jr      nz,cm_gen
        call    vrd1                    ; the pattern
        ld      b,a
        ld      a,(fold)
        or      a
        jr      z,cm_all
        cp      PX_SKY
        jr      z,cm_sky
        cp      PX_DIRT
        jr      nz,cm_gen
        ld      a,b                     ; dirt pixels only
        and     c
        ld      c,a
        jr      cm_all
cm_sky: ld      a,b                     ; sky pixels only
        cpl
        and     c
        ld      c,a
cm_all: ld      a,c
        or      a
        ret     z
        ld      a,(fv)
        cp      PX_FX
        jr      z,cm_fx
        cp      PX_DIRT
        jr      z,cm_d
        ld      a,c                     ; sky: the bits off
        cpl
        and     b
        jr      cm_w
cm_d:   ld      a,c
        or      b
cm_w:   cp      b
        ret     z
        jp      vwr1
cm_fx:  ld      a,b                     ; fire: a run of all sky or all dirt becomes fire + that
        or      a
        jr      z,cm_fs
        cp      $FF
        jr      nz,cm_gen
        ld      a,(sy_fa)               ; all dirt: fire's colour on dirt
        rlca
        rlca
        rlca
        rlca
        ld      e,a
        ld      a,(sy_d)
        jr      cm_fw
cm_fs:  ld      a,(sy_fa)               ; all sky: fire's colour on sky
        rlca
        rlca
        rlca
        rlca
        ld      e,a
        ld      a,(sy_s)
cm_fw:  or      e
        ld      e,a
        push    hl
        ld      a,c
        call    vwr1                    ; the pattern: the fire's pixels
        pop     hl
        ld      a,h
        add     a,$20
        ld      h,a
        ld      a,e
        jp      vwr1
cm_gen: ld      a,c
        jp      run_apply

; the whole cells vs_cx .. vs_end: HL = the next cell's pattern address
; cellhl: HL from vs_cx
cellhl: ld      a,(vs_cx)
        rlca
        rlca
        rlca
        ld      hl,vs_ly
        or      (hl)
        ld      l,a
        ld      a,(vs_hi)
        ld      h,a
        ret

; full_next: the next whole cell; Z when there is none
full_next:
        ld      a,(vs_end)
        ld      hl,vs_cx
        cp      (hl)
        ret     z
        inc     (hl)
        or      1
        ret

full_gen:
fg_l:   call    cellhl
        ld      a,$FF
        call    run_apply
        call    full_next
        jr      nz,fg_l
        ret

; full_blind: every cell written whole (a dead CELL3 entry may stay: swept later)
full_blind:
        ld      a,1
        ld      (c3_stale),a
        ld      a,(vs_bd)
        ld      d,a
        ld      a,(vs_bc)
        ld      e,a
fb_l:   push    de
        call    cellhl
        pop     de
        call    run_wr
        call    full_next
        jr      nz,fb_l
        ret

; full_sky: sky becomes fv in whole cells: a plain run of all sky is written, one of
; all dirt kept; anything else (fire, a mixed run) goes through the codec
full_sky:
fs_l:   call    cellhl
        ld      a,h
        add     a,$20
        ld      h,a
        call    vrd1                    ; the colour byte
        ld      d,a
        ld      a,(vs_sk)
        cp      d
        jr      nz,fs_gen
        call    cellhl
        call    vrd1                    ; the pattern
        or      a
        jr      nz,fs_nz
        ld      a,(fv)                  ; all sky
        cp      PX_SKY
        jr      z,fs_nx
        ld      a,(vs_bd)
        ld      d,a
        ld      a,(vs_bc)
        ld      e,a
        call    cellhl
        call    run_wr
        jr      fs_nx
fs_nz:  cp      $FF                     ; all dirt: nothing to change
        jr      z,fs_nx
fs_gen: call    cellhl
        ld      a,$FF
        call    run_apply
fs_nx:  call    full_next
        jr      nz,fs_l
        ret

; full_fire: fire becomes sky in whole cells: a plain run has none
full_fire:
ff_l:   call    cellhl
        ld      a,h
        add     a,$20
        ld      h,a
        call    vrd1
        ld      d,a
        ld      a,(vs_sk)
        cp      d
        jr      z,ff_nx
        call    cellhl
        ld      a,$FF
        call    run_apply
ff_nx:  call    full_next
        jr      nz,ff_l
        ret

; ---- the ellipse (fld.asm's: row dy is erx * q32[dy * 32 / ery] / 64 wide) ------
q32:    defb    64,64,64,63,63,62,62,61,60,59,57,56,54,53,51,49
        defb    46,44,41,38,35,32,28,24,20,15,10,5,0,0,0,0,0

; fld_ellipse: the ellipse at (ex, ey), radii erx, ery; emode 0: fv over every
; pixel, 1: fv over sky, 2: sky over fire
fld_ellipse:
        ld      a,(ery)
        or      a
        jr      nz,el_r
        inc     a
        ld      (ery),a
el_r:   srl     a
        ld      (el_rem),a
        xor     a
        ld      (el_dy),a
        ld      (el_i),a
el_row: ld      a,(el_i)
        ld      e,a
        ld      d,0
        ld      hl,q32
        add     hl,de
        ld      e,(hl)
        ld      a,(erx)
        call    mul8
        ld      de,32
        add     hl,de
        add     hl,hl
        add     hl,hl
        ld      l,h
        ld      h,0
        jr      nc,el_h
        inc     h
el_h:   ld      (el_hw),hl
        ld      a,(el_dy)
        ld      e,a
        ld      d,0
        ld      hl,(ey)
        or      a
        sbc     hl,de
        ld      (fy),hl
        call    erow
        ld      a,(el_dy)
        or      a
        jr      z,el_nx
        ld      e,a
        ld      d,0
        ld      hl,(ey)
        add     hl,de
        ld      (fy),hl
        call    erow
el_nx:  ld      a,(ery)
        ld      b,a
        ld      a,(el_dy)
        cp      b
        ret     nc
        inc     a
        ld      (el_dy),a
        ld      a,(el_rem)
        add     a,32
        ld      (el_rem),a
el_i2:  ld      a,(ery)
        ld      b,a
        ld      a,(el_rem)
        cp      b
        jr      c,el_row
        sub     b
        ld      (el_rem),a
        ld      a,(el_i)
        cp      32
        jr      nc,el_i2
        inc     a
        ld      (el_i),a
        jr      el_i2

erow:   ld      hl,(ex)
        ld      de,(el_hw)
        or      a
        sbc     hl,de
        ld      (fx),hl
        ld      hl,(ex)
        add     hl,de
        ld      (fx1),hl
        ld      a,(emode)
        or      a
        jr      nz,er_1
        xor     a
        ld      (fold),a
        jp      vspan
er_1:   cp      1
        jr      nz,er_2
        ld      a,PX_SKY
        ld      (fold),a
        jp      vspan
er_2:   ld      a,PX_FX
        ld      (fold),a
        ld      a,PX_SKY
        ld      (fv),a
        jp      vspan

mul8:   ld      hl,0
        ld      d,0
        ld      b,8
m8_l:   add     hl,hl
        rlca
        jr      nc,m8_n
        add     hl,de
m8_n:   djnz    m8_l
        ret

; ---- a settle: TERRAIN column entries into the columns from fx ----------------
        defc    I_P = 0                 ; 2: the entry's next end
        defc    I_K = 2                 ; ends left
        defc    I_V = 3                 ; the run's value: 0 sky, 1 dirt
        defc    I_E = 4                 ; its end (the field's lines at most)
        defc    I_M = 5                 ; its column's bit in the byte
        defc    I_SIZE = 6
        defc    FLINES = 168

; rde: A = the byte at DE: a column entry (a settle's: in the script, which is in VRAM; the terrain
; frames': in RAM). Keeps BC, DE, HL.
        IFDEF   SCRIPT_VRAM
rde:    ld      a,d
        sub     SCRIPT_V / 256          ; the script's pages in VRAM (3Bh-3Dh): VRAM; else RAM
        cp      3
        jr      c,rde_v
        ld      a,(de)
        ret
rde_v:  push    hl
        ex      de,hl
        call    vget
        ex      de,hl
        pop     hl
        ret
        ELSE
rde:    ld      a,(de)
        ret
        ENDIF

; fld_cols: fncols columns from fx on become the entries at fent (fx, fent
; past them after); the columns that share a run are written together
fld_cols:
        ld      a,(fncols)
        or      a
        ret     z
cs_next:
        ld      a,(fx)
        and     7
        ld      b,a
        ld      a,8
        sub     b
        ld      hl,fncols
        cp      (hl)
        jr      c,cs_k
        ld      a,(hl)
cs_k:   ld      (g_k),a
        call    group
        ld      a,(g_k)
        ld      e,a
        ld      d,0
        ld      hl,(fx)
        add     hl,de
        ld      (fx),hl
        ld      a,(fncols)
        sub     e
        ld      (fncols),a
        jr      nz,cs_next
        ret

group:  ld      a,(fx)
        and     7
        ld      hl,bit8
        ld      e,a
        ld      d,0
        add     hl,de
        ld      a,(hl)
        ld      (g_bit),a
        xor     a
        ld      (g_mask),a
        ld      hl,its
        ld      a,(g_k)
        ld      b,a
gi_l:   push    bc
        push    hl
        ld      a,(g_bit)
        push    hl
        ld      de,I_M
        add     hl,de
        ld      (hl),a
        pop     hl
        ld      c,a
        ld      a,(g_mask)
        or      c
        ld      (g_mask),a
        ld      a,c
        srl     a
        ld      (g_bit),a
        call    iinit
        ld      e,a
        ld      d,0
        ld      hl,(fent)
        add     hl,de
        ld      (fent),hl
        pop     hl
        ld      de,I_SIZE
        add     hl,de
        pop     bc
        djnz    gi_l
        xor     a
        ld      (g_cur),a
gl_m:   ld      hl,its
        ld      a,(g_k)
        ld      b,a
        ld      c,FLINES
        ld      e,0
gl_e:   push    hl
        inc     hl
        inc     hl
        inc     hl
        ld      a,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        or      a
        jr      z,gl_s
        ld      a,(hl)
        or      e
        ld      e,a
gl_s:   ld      a,d
        cp      c
        jr      nc,gl_n
        ld      c,a
gl_n:   pop     hl
        push    de
        ld      de,I_SIZE
        add     hl,de
        pop     de
        djnz    gl_e
        ld      a,(g_cur)
        cp      c
        jr      nc,gl_adv
        ld      (r_cur),a
        ld      a,c
        ld      (r_cnt),a
        ld      a,e
        ld      (sp_d),a
        push    bc
        call    vrows
        pop     bc
gl_adv: ld      a,c
        ld      (g_cur),a
        cp      FLINES
        ret     nc
        ld      hl,its
        ld      a,(g_k)
        ld      b,a
ga_l:   push    hl
        ld      de,I_E
        add     hl,de
        ld      a,(g_cur)
        cp      (hl)
        pop     hl
        jr      c,ga_n
        call    inext
ga_n:   ld      de,I_SIZE
        add     hl,de
        djnz    ga_l
        jr      gl_m

; iinit: iterator HL reads the entry at fent; A = its length (keeps HL, B)
iinit:  push    hl
        ld      de,(fent)
        inc     hl
        inc     hl
        ld      (hl),0
        inc     hl
        ld      (hl),0
        dec     hl
        dec     hl
        dec     hl
        call    rde
        cp      $F0
        jr      z,ii_e
        jr      c,ii_p
        and     $0F
        add     a,a
        ld      c,a
        inc     de
        ld      (hl),e
        inc     hl
        ld      (hl),d
        inc     hl
        ld      (hl),c
        dec     hl
        dec     hl
        call    iload
        ld      a,c
        inc     a
        pop     hl
        ret
ii_p:   ld      (hl),e
        inc     hl
        ld      (hl),d
        inc     hl
        ld      (hl),1
        dec     hl
        dec     hl
ii_e:   call    iload
        ld      a,1
        pop     hl
        ret

inext:  push    hl
        inc     hl
        inc     hl
        inc     hl
        ld      a,(hl)
        xor     1
        ld      (hl),a
        pop     hl
iload:  push    hl
        push    bc
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      a,(hl)
        ld      c,FLINES
        or      a
        jr      z,il_s
        dec     (hl)
        call    rde
        inc     de
        dec     hl
        ld      (hl),d
        dec     hl
        ld      (hl),e
        inc     hl
        inc     hl
        cp      FLINES+1
        jr      nc,il_s
        ld      c,a
il_s:   inc     hl
        inc     hl
        ld      (hl),c
        pop     bc
        pop     hl
        ret

; vrows: lines r_cur .. r_cnt-1 of the group's run column (fx >> 3): the group's
; columns (g_mask) become sp_d's bits, no fire. A whole run (mask FF) is written
; blind; a part of one: a plain run (dirt bits) by its pattern byte alone, else the codec.
vrows:  ld      a,(fx)
        and     $F8
        ld      (vr_cx8),a
        ld      a,1
        ld      (c3_stale),a
vr_l:   ld      a,(r_cur)
        ld      hl,r_cnt
        cp      (hl)
        ret     nc
        and     7                       ; a whole cell (8 lines) inside the segment: in bursts
        jr      nz,vr_ln
        ld      a,(r_cur)
        add     a,8
        ld      hl,r_cnt
        cp      (hl)
        jr      c,vr_c8
        jr      nz,vr_ln
vr_c8:  ld      a,(g_mask)
        cp      $FF
        jr      z,vr_cb
        ld      a,(r_cur)               ; part of a run: only where no fire (nor star) may be
        call    fr_test
        jr      nz,vr_ln
        ld      a,(r_cur)
        call    cell_part
        jr      vr_c8n
vr_cb:  ld      a,(r_cur)
        call    cell_blind
vr_c8n: ld      a,(r_cur)
        add     a,8
        ld      (r_cur),a
        jp      vr_l
vr_ln:  ld      a,(r_cur)
        ld      (fy),a
        call    sty
        ld      a,(fy)
        ld      b,a
        and     7
        ld      hl,vr_cx8
        or      (hl)
        ld      l,a
        ld      a,b
        rrca
        rrca
        rrca
        and     $1F
        ld      h,a
        ld      a,(g_mask)
        cp      $FF
        jr      nz,vr_part
        ld      a,(sy_col)
        ld      e,a
        ld      a,(sp_d)
        ld      d,a
        call    run_wr
        jr      vr_n
vr_part:
        ld      (a_adr),hl
        ld      a,h
        add     a,$20
        ld      h,a
        call    vrd1                    ; the colour byte
        ld      d,a
        ld      hl,(a_adr)
        ld      a,(sy_col)
        cp      d
        jr      nz,vr_gen
        call    vrd1                    ; the pattern
        ld      b,a
        ld      a,(g_mask)
        ld      e,a
        cpl
        and     b
        ld      c,a
        ld      a,(sp_d)
        and     e
        or      c
        cp      b
        jr      z,vr_n
        ld      hl,(a_adr)
        call    vwr1
        jr      vr_n
vr_gen: call    run_dec
        ld      a,(g_mask)
        cpl
        ld      e,a
        ld      a,b
        and     e
        ld      b,a
        ld      a,c
        and     e
        ld      c,a
        ld      a,(g_mask)
        ld      e,a
        ld      a,(sp_d)
        and     e
        or      c
        ld      c,a
        ld      hl,(a_adr)
        call    run_enc
vr_n:   ld      hl,r_cur
        inc     (hl)
        jp      vr_l

; fr_mark: A = a line: its cell row may now hold fire. fr_test: Z when it may not.
fr_mark:
        call    fr_loc
        or      c
        ld      (hl),a
        ret
fr_test:
        call    fr_loc
        and     c
        ret
; fr_loc: A = a line -> HL = its fr_rows byte, A = that byte, C = its bit
fr_loc: rrca
        rrca
        rrca
        and     $1F
        ld      b,a
        and     7
        ld      e,a
        ld      d,0
        ld      hl,bit8
        add     hl,de
        ld      c,(hl)
        ld      a,b
        rrca
        rrca
        rrca
        and     3
        ld      e,a
        ld      hl,fr_rows
        add     hl,de
        ld      a,(hl)
        ret

; fire_rows_clear: the shot is over and the fire gone: every run is plain again
fire_rows_clear:
        ld      a,(sy_kind)             ; (a star sky's runs are not plain: every row stays flagged)
        cp      2
        ld      a,0
        jr      nz,fc_fl
        ld      a,$FF
fc_fl:  ld      (fr_rows),a
        ld      (fr_rows+1),a
        ld      (fr_rows+2),a
        ret

; cell_part: A = a cell's first line, its row fire-free (every run plain): the group's
; columns of its 8 pattern bytes become sp_d's bits: read in a burst, merged, written back
cell_part0:
        ld      (cb_y),a
        rrca
        rrca
        rrca
        and     $1F
        ld      h,a
        ld      a,(vr_cx8)
        ld      l,a
        ld      (cb_adr),hl
        call    vd
        ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        out     (VDP_CTRL),a
        call    vd
        ld      hl,cb_buf
        ld      b,8
cp_r:   in      a,(VDP_DATA)
        ld      (hl),a
        inc     hl
        call    vd
        djnz    cp_r
        ld      hl,cb_buf
        ld      a,(g_mask)
        ld      c,a
        cpl
        ld      e,a
        ld      a,(sp_d)
        and     c
        ld      d,a
        ld      b,8
cp_m:   ld      a,(hl)
        and     e
        or      d
        ld      (hl),a
        inc     hl
        djnz    cp_m
        ld      hl,(cb_adr)
        call    vd
        ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        or      $40
        out     (VDP_CTRL),a
        ld      hl,cb_buf
        ld      b,8
cp_w:   ld      a,(hl)
        out     (VDP_DATA),a
        inc     hl
        call    vd
        djnz    cp_w
        ret

; col_of: A = line y -> A = the plain colour (dirt on sky) of that line; clobbers BC, DE, HL.
; The same colours as sty's, from the key table alone (no fire or star work).
col_of: ld      e,a
        ld      d,0
        ld      hl,(sy_kp)
        add     hl,de
        ld      a,(hl)
        ld      hl,sy_ckey
        cp      (hl)
        jr      nz,co_miss
        ld      a,(sy_ccol)
        ret
co_miss:
        ld      (hl),a
        ld      c,a
        and     $0F                     ; the sky: row[idx]
        ld      e,a
        ld      d,0
        ld      hl,(sy_sp)
        add     hl,de
        ld      b,(hl)
        ld      a,c                     ; the dirt: d0 above the deep level, d1 below
        and     $10
        ld      a,(sy_d0)
        jr      z,cc_d
        ld      a,(sy_d1)
cc_d:   cp      b
        jr      nz,cc_ok
        ld      c,a                     ; = the sky's: the palette's other colour, else grey / gold
        ld      a,(sy_d0)
        cp      c
        jr      nz,cc_x
        ld      a,(sy_d1)
cc_x:   cp      b
        jr      nz,cc_ok
        ld      a,14
        cp      b
        jr      nz,cc_ok
        ld      a,10
cc_ok:  rlca
        rlca
        rlca
        rlca
        or      b
        ld      (sy_ccol),a
        ret

; cell_blind: A = a cell's first line (a multiple of 8): its 8 pattern bytes are all
; sp_d, its 8 colour bytes the lines' plain colours: two address sets and 16 writes
cell_blind0:
        ld      (cb_y),a
        call    fr_test                 ; fire in this row: the colours are written too
        ld      a,0
        jr      z,cb_nf
        inc     a
cb_nf:  ld      (cb_fire),a
        ld      a,(cb_y)
        rrca
        rrca
        rrca
        and     $1F
        ld      h,a
        ld      a,(vr_cx8)
        ld      l,a
        call    vd
        ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        or      $40
        out     (VDP_CTRL),a
        ld      a,(sp_d)
        ld      d,a
        ld      b,8
cb_p:   ld      a,d
        out     (VDP_DATA),a
        call    vd
        djnz    cb_p
        ld      a,(cb_fire)             ; no fire in the row: its colours are the plain ones already
        or      a
        ret     z
        ld      a,h
        add     a,$20
        or      $40
        ld      h,a
        call    vd
        ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        out     (VDP_CTRL),a
        ld      a,(cb_y)
        ld      c,a
        ld      b,8
cb_c:   push    bc
        ld      a,c
        call    col_of
        pop     bc
        out     (VDP_DATA),a
        inc     c
        djnz    cb_c
        ret

; ---- CELL3's sweep ------------------------------------------------------------
; vrd1: HL = VRAM address -> A = the byte
vrd10:   call    vd
        ld      a,l
        out     (VDP_CTRL),a
        ld      a,h
        out     (VDP_CTRL),a
        call    vd
        in      a,(VDP_DATA)
        ret

; c3_sweep: when a blind write may have left dead entries: every entry whose run
; no longer wears a set-B colour is dropped. Slots 127 .. 0: a dead entry (or a
; tombstone) right before an empty slot becomes empty itself, so chains shrink.
c3_sweep:
        ld      a,(c3_stale)
        or      a
        ret     z
        xor     a
        ld      (c3_stale),a
        ld      (sw_ne),a               ; (slot 0 follows slot 127: not known empty)
        ld      a,127
        ld      (sw_s),a
sw_lp:  ld      a,(sw_s)
        call    c3_addr
        call    vrd3                    ; B = key lo, C = key hi
        ld      a,c
        cp      $FF
        jr      nz,sw_key
        ld      a,b                     ; FF FF: empty; FE FF: a tombstone
        cp      $FF
        jr      nz,sw_tomb
        ld      a,1
        ld      (sw_ne),a
        jr      sw_nx
sw_key: ld      h,c                     ; a live entry: is its run still set B?
        ld      l,b
        ld      de,$2000
        add     hl,de
        call    vrd1
        rrca
        rrca
        rrca
        rrca
        and     $0F
        cp      6
        jr      z,sw_live
        cp      13
        jr      z,sw_live
        cp      9
        jr      z,sw_live
        cp      8
        jr      z,sw_live
sw_tomb:
        ld      a,(sw_s)                ; dead: empty before an empty slot, else a tombstone
        call    c3_addr
        ld      a,(sw_ne)
        or      a
        ld      b,$FE
        jr      z,sw_wr
        ld      b,$FF
sw_wr:  ld      c,$FF
        ld      e,0
        call    vwr3
        ld      a,(sw_ne)
        jr      sw_nx
sw_live:
        xor     a
        ld      (sw_ne),a
sw_nx:  ld      hl,sw_s
        ld      a,(hl)
        or      a
        ret     z
        dec     (hl)
        jr      sw_lp
