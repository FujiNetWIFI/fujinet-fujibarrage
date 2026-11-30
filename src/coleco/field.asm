; field.asm -- the field screen: Graphics II as a picture (the codec, vfld.asm), the name table
; the identity map, the HUD in the three rows under it. Fixed code.
;
;   field_enter   set up the VDP for the field: the sky and the dirt from the state, a clear
;                 field, the whole field asked for (R with tv FF); the display on
;   text_mode     back to the text screens' glyph sets (txt_clear calls it when it must)
;   gflush        the terrain columns collected (gbuf) drawn (fld_cols)

; field_enter: the field screen up (call when the state says a game is on)
field_enter:
        call    gfx_begin               ; the display blank, no frame interrupt
        ld      hl,VR_NAME              ; the name table: cell n is character n (each third)
        ld      a,l
        out     (VDPC),a
        ld      a,h
        or      $40
        out     (VDPC),a
        ld      b,3
fe_n3:  ld      c,0
fe_n:   ld      a,c
        out     (VDPD),a
        call    vd
        inc     c
        jr      nz,fe_n
        djnz    fe_n3
        ld      hl,0                    ; every pattern blank, every colour black
        ld      bc,$1800
        xor     a
        call    vfill
        ld      hl,$2000
        ld      bc,$1800
        ld      a,$11
        call    vfill
        ld      hl,ST_V+OFF_SKY         ; the round's look: the sky, the dirt's palette
        call    vget
        ld      (t0),a
        ld      hl,ST_V+OFF_PALETTE
        call    vget
        ld      b,a
        ld      a,(t0)
        call    fld_setup
        call    fld_clear               ; (the display is blank: fast)
        xor     a
        ld      (gcols),a
        ld      hl,gbuf
        ld      (gbp),hl
        ld      a,1
        ld      (fieldon),a
        ld      a,S_FIELD               ; (the link: a script waiting runs it flat out)
        ld      (shown),a
        ld      a,$FF                   ; the whole field: R with tv FF, after the gap
        ld      (ntv),a
        ld      hl,rhold
        set     7,(hl)
        ld      hl,$1B80                ; the tank sprites' patterns (names 112 up)
        ld      de,tank_pats
        ld      bc,304
        call    vwrite
        call    gfx_show
        jp      field_update

; text_mode: from the field back to the text screens: the font and the colours again
text_mode:
        xor     a
        ld      (fieldon),a
        call    gfx_begin
        call    gfx_init
        jp      gfx_show

; gput: A = a byte onto the column entries collected (gbuf). Keeps DE.
gput:   ld      hl,(gbp)
        ld      (hl),a
        inc     hl
        ld      (gbp),hl
        ret

; gcheck: a new entry is to start: room for a whole one (31 bytes at most) else the group so
; far is drawn first; a first entry of a group notes its column. Keeps DE.
gcheck: push    de
        ld      hl,(gbp)
        ld      de,gbuf+GBSZ-32
        or      a
        sbc     hl,de
        jr      c,gc1
        call    gflush
gc1:    ld      a,(gcols)
        or      a
        jr      nz,gc2
        ld      a,(gx)
        ld      (gx0),a
gc2:    pop     de
        ret

; gflush: the columns collected (gcols, from column gx0) are drawn: fld_cols, the group's
; columns written together. Nothing is drawn when the field isn't on (they are parsed only).
gflush: ld      a,(gcols)
        or      a
        ret     z
        ld      a,(fieldon)
        or      a
        jr      z,gf9
        ld      a,(gx0)
        ld      l,a
        ld      h,0
        ld      (fx),hl
        ld      hl,gbuf
        ld      (fent),hl
        ld      a,(gcols)
        ld      (fncols),a
        call    fld_cols
gf9:    xor     a
        ld      (gcols),a
        ld      hl,gbuf
        ld      (gbp),hl
        ld      a,(gx)
        ld      (gx0),a
        ret

; ---- the tanks: sprites -------------------------------------------------------------------------
; The seats' colours (the tanks' too): the Adam's table
seat_col: defb  8, 11, 15, 3, 13, 9, 7, 10, 14, 12

; vwrite_l: vwrite under the VDP lock
vwrite_l:
        call    vlock
        call    vd
        call    vwrite
        call    vd
        jp      vfree

; getseat: A = a seat: its record (25 bytes) copied out of VRAM into sbuf
getseat:
        ld      e,a
        add     a,a
        add     a,a
        add     a,a
        ld      d,a                     ; 8 s
        add     a,a                     ; 16 s
        add     a,d                     ; 24 s
        add     a,e                     ; 25 s
        ld      l,a
        ld      h,0
        ld      de,ST_V+OFF_SEATS
        add     hl,de
        ld      de,sbuf
        ld      b,SEAT_SIZE
gs1:    call    vget
        ld      (de),a
        inc     de
        inc     hl
        djnz    gs1
        ret

; sprites_update: the seats' tanks as sprites (ours first: the highest priority). The VDP
; shows four on a line, the rest vanish (the bitmap's overlay for them is later).
sprites_update:
        xor     a
        ld      (t0),a                  ; the sprite index
        ld      a,(myseat)
        cp      SEATS
        jr      nc,su_o
        call    su_one
su_o:   xor     a
        ld      (t1),a
su_l:   ld      a,(t1)
        ld      hl,myseat
        cp      (hl)
        jr      z,su_n
        call    su_one
su_n:   ld      hl,t1
        inc     (hl)
        ld      a,(hl)
        cp      SEATS
        jr      nz,su_l
        ld      a,(t0)                  ; the end of the list
        cp      32
        ret     nc
        add     a,a
        add     a,a
        ld      l,a
        ld      h,0
        ld      de,VR_SAT
        add     hl,de
        ld      a,$D0
        ld      (sprbuf),a
        ld      de,sprbuf
        ld      bc,1
        jp      vwrite_l

; su_one: seat A's tank: a sprite if it is on and alive. Only the six fields it needs are read.
su_one: ld      (su_s),a
        push    ix
        call    seat_v
        push    hl
        pop     ix                      ; IX: the seat's record in VRAM
        ld      a,P_KIND
        call    sf_get
        or      a
        jp      z,su_x
        ld      a,P_FLAGS
        call    sf_get
        and     PF_ALIVE
        jp      z,su_x
        ld      a,P_X                   ; x - 3: the sprite's left
        call    sf_get
        ld      l,a
        ld      a,P_X+1
        call    sf_get
        ld      h,a
        ld      de,-3
        add     hl,de
        ld      a,h
        or      a
        jp      nz,su_x                 ; (off the field)
        ld      a,l
        ld      (sprbuf+1),a
        ld      a,P_Y                   ; the foot at the sprite's bottom row: Y = foot - 8
        call    sf_get
        sub     8
        ld      (sprbuf),a
        ld      a,P_ANGLE               ; the pattern: 112 + (angle + 5) / 10, +19 ours (pennant)
        call    sf_get
        cp      181
        jr      c,su_a
        ld      a,180
su_a:   add     a,5
        ld      b,$FF
su_d:   inc     b
        sub     10
        jr      nc,su_d
        ld      a,(su_s)
        ld      hl,myseat
        cp      (hl)
        ld      a,b
        jr      nz,su_p
        add     a,19
su_p:   add     a,112
        ld      (sprbuf+2),a
        ld      a,(su_s)                ; its colour
        ld      e,a
        ld      d,0
        ld      hl,seat_col
        add     hl,de
        ld      a,(hl)
        ld      (sprbuf+3),a
        ld      a,(t0)                  ; into the attribute table at its index
        cp      32
        jr      nc,su_x
        add     a,a
        add     a,a
        ld      l,a
        ld      h,0
        ld      de,VR_SAT
        add     hl,de
        ld      de,sprbuf
        ld      bc,4
        call    vwrite_l
        ld      hl,t0
        inc     (hl)
su_x:   pop     ix
        ret

; sf_get: A = a field's offset: its byte from the seat record IX points at (in VRAM)
sf_get: ld      e,a
        ld      d,0
        push    ix
        pop     hl
        add     hl,de
        jp      vget

; ---- the HUD: three rows of cells under the field ---------------------------------------------------
; Row r (0-2), column c: the cell's character is 160 + 32 r + c (the third's last 96 codes); a
; string is drawn by writing each glyph's pattern and its colour rows into those cells.
; hud_at: HL = a string, D = row (0-2), E = column, C = the colour byte (ink << 4 | ground)
hud_at: ld      a,c
        ld      (hu_c),a
        ld      a,d
        rlca
        rlca
        rlca
        rlca
        rlca
        and     $E0
        add     a,e
        add     a,160
        ld      (hu_code),a
ha1:    ld      a,(hl)
        or      a
        ret     z
        push    hl
        call    hud_cell
        ld      hl,hu_code
        inc     (hl)
        pop     hl
        inc     hl
        jr      ha1

; hud_cell: A = a character: its glyph into the cell hu_code, the colour hu_c
hud_cell:
        cp      $60
        jr      c,hc1
        sub     $20
hc1:    sub     $20
        jr      nc,hc2
        xor     a
hc2:    cp      64
        jr      c,hc3
        xor     a
hc3:    ld      l,a
        ld      h,0
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      de,_font8
        add     hl,de
        push    hl                      ; the glyph
        ld      a,(hu_code)             ; the cell's pattern: 1000h + 8 code (the third's)
        ld      l,a
        ld      h,0
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      de,$1000
        add     hl,de
        pop     de                      ; DE: the glyph
        push    hl
        call    vlock
        call    vd
        ld      a,l
        out     (VDPC),a
        ld      a,h
        or      $40
        out     (VDPC),a
        ld      b,8
hc_p:   ld      a,(de)
        out     (VDPD),a
        inc     de
        call    vd
        djnz    hc_p
        pop     hl                      ; its colour rows: +2000h
        ld      a,h
        add     a,$20
        ld      h,a
        call    vd
        ld      a,l
        out     (VDPC),a
        ld      a,h
        or      $40
        out     (VDPC),a
        ld      a,(hu_c)
        ld      b,8
hc_c:   out     (VDPD),a
        call    vd
        djnz    hc_c
        jp      vfree

; hb_num3: A as three digits at DE (zero-padded), DE past them
hb_num3: ld     b,'0'-1
hn1:    inc     b
        sub     100
        jr      nc,hn1
        add     a,100
        push    af
        ld      a,b
        ld      (de),a
        inc     de
        pop     af
        ld      b,'0'-1
hn2:    inc     b
        sub     10
        jr      nc,hn2
        add     a,10
        push    af
        ld      a,b
        ld      (de),a
        inc     de
        pop     af
        add     a,'0'
        ld      (de),a
        inc     de
        ret
; hb_ch: A a character at DE
hb_ch:  ld      (de),a
        inc     de
        ret
; hb_str: the string at HL at DE (no NUL)
hb_str: ld      a,(hl)
        or      a
        ret     z
        ld      (de),a
        inc     de
        inc     hl
        jr      hb_str

; hud_update: our seat's line (name, angle, power), its energy and weapon, the wind and the clock
hud_update:
        ld      a,(myseat)
        cp      SEATS
        ret     nc
        ld      (su_s),a
        ld      hl,ST_V+OFF_TIMER       ; the state's values first, in RAM (the VDP has one address)
        call    vget
        ld      (hu_t),a
        ld      hl,ST_V+OFF_WIND
        call    vget
        ld      (hu_w),a
        inc     hl
        call    vget
        ld      (hu_w+1),a
        ld      a,(su_s)
        call    getseat
        ld      a,(wasmine)             ; our turn: the local aim, not the state's
        or      a
        jr      z,hu_na
        ld      a,(aima)
        ld      (sbuf+P_ANGLE),a
        ld      hl,(aimp)
        ld      (sbuf+P_POWER),hl
        ld      a,(aimw)
        ld      (sbuf+P_WEAPON),a
hu_na:  ld      a,(talk_left)           ; a balloon has row 0
        or      a
        jr      nz,hu_r1
        ld      de,hbuf                 ; row 0: NAME  A nnn  P nnn  (in the seat's colour)
        ld      hl,sbuf
        ld      b,8
hu1:    ld      a,(hl)
        or      a
        jr      nz,hu2
        ld      a,' '
hu2:    ld      (de),a
        inc     de
        inc     hl
        djnz    hu1
        ld      hl,s_ang
        call    hb_str
        ld      a,(sbuf+P_ANGLE)
        call    hb_num3
        ld      hl,s_pwr
        call    hb_str
        ld      hl,(sbuf+P_POWER)       ; power / 10 (0-100)
        ld      bc,0
hu3:    ld      a,h
        or      a
        jr      nz,hu4
        ld      a,l
        cp      10
        jr      c,hu5
hu4:    ld      a,l
        sub     10
        ld      l,a
        jr      nc,hu4a
        dec     h
hu4a:   inc     c
        jr      hu3
hu5:    ld      a,c
        call    hb_num3
        xor     a
        ld      (de),a
        ld      a,(su_s)                ; the seat's colour on black
        ld      e,a
        ld      d,0
        ld      hl,seat_col
        add     hl,de
        ld      a,(hl)
        rlca
        rlca
        rlca
        rlca
        or      1
        ld      c,a
        ld      hl,hbuf
        ld      de,0
        call    hud_at
hu_r1:  ld      de,hbuf                 ; row 1: ENERGY nnn  WEAPON nn
        ld      hl,s_eng
        call    hb_str
        ld      a,(sbuf+P_ENERGY)
        call    hb_num3
        ld      hl,s_wpn
        call    hb_str
        ld      a,(sbuf+P_WEAPON)
        call    hb_num3
        xor     a
        ld      (de),a
        ld      hl,hbuf
        ld      de,1*256
        ld      c,$F1
        call    hud_at
        ld      a,(itmode)              ; the items line has row 2
        or      a
        jp      nz,it_draw
        ld      de,hbuf                 ; row 2: WIND +/-nnn  TIME nnn
        ld      hl,s_wind
        call    hb_str
        ld      a,(hu_w+1)
        and     $80
        ld      a,'+'
        jr      z,hu6
        ld      a,'-'
hu6:    call    hb_ch
        ld      a,(hu_w)
        ld      b,a
        ld      a,(hu_w+1)
        and     $80
        ld      a,b
        jr      z,hu7
        neg
hu7:    call    hb_num3
        ld      hl,s_time
        call    hb_str
        ld      a,(hu_t)
        call    hb_num3
        xor     a
        ld      (de),a
        ld      hl,hbuf
        ld      de,2*256
        ld      c,$B1
        jp      hud_at

; field_update: the state changed: the tanks and the HUD
field_update:
        ld      a,(fieldon)
        or      a
        ret     z
        call    sprites_update
        jp      hud_update

s_ang:  defb    "  A ", 0
s_pwr:  defb    "  P ", 0
s_eng:  defb    "ENERGY ", 0
s_wpn:  defb    "  WEAPON ", 0
s_wind: defb    "WIND ", 0
s_time: defb    "  TIME ", 0
