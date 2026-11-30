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
        ld      a,$FF                   ; the whole field: R with tv FF, after the gap
        ld      (ntv),a
        ld      hl,rhold
        set     7,(hl)
        jp      gfx_show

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
