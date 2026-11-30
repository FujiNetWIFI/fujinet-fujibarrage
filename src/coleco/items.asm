; items.asm -- the items line and the defence window (src/play.c's items_frame on the HUD's last row).
; '*' opens the line on our turn (or it opens itself when the defence window starts): the disc's
; left/right step through the guidance, the fuel and the defences we own (ids 33-47 but the
; Defense Computer; the window: 39-45 and 47 only), FIRE takes the one shown:
;   a guidance item (33-37)  -> TARGET: left/right pick a tank, FIRE keeps it (sent with our shot)
;   fuel (38)                -> DRIVE: left/right drive (ACT_DRIVE every 8 frames), FIRE closes
;   anything else            -> ACT_USE(id) (the parachute and the fuse stay open: they toggle)
; '*' closes it; in the defence window '#' sends ACT_DONE.
        defc    IM_ITEM = 1
        defc    IM_TARGET = 2
        defc    IM_DRIVE = 3
        defc    I_GUIDE_LAST = 37
        defc    I_CHUTE = 39
        defc    I_DEFCOMP = 46

; items_tick: every frame the field is up (before aim_tick)
items_tick:
        ld      a,(fieldon)
        or      a
        ret     z
        ld      a,(talk_left)           ; a balloon's time: the HUD's top row again when it is up
        or      a
        jr      z,it_nt
        dec     a
        ld      (talk_left),a
        call    z,hud_update
it_nt:
        ld      hl,ST_V+OFF_PHASE
        call    vget
        ld      b,0
        cp      PH_DEFENSE
        jr      z,it_def
        cp      PH_AIM
        jr      nz,it_set
        ld      a,(wasmine)             ; our turn
        or      a
        jr      z,it_set
        ld      b,1
        jr      it_set
it_def: ld      a,(myseat)              ; the window: ours, with a Defense Computer, not done
        cp      SEATS
        jr      nc,it_set
        call    seat_v
        ld      de,P_FLAGS
        add     hl,de
        call    vget
        and     PF_DEFENSE|PF_DONE
        cp      PF_DEFENSE
        jr      nz,it_set
        ld      b,2
it_set: ld      a,(itph)
        cp      b
        jr      z,it_go
        ld      a,b                     ; the availability changed
        ld      (itph),a
        ld      a,$FF                   ; (a fresh turn: no guidance chosen)
        ld      (guide),a
        ld      (target),a
        ld      a,(itmode)
        or      a
        jr      z,it_op
        xor     a                       ; it ended while open: closed
        ld      (itmode),a
        call    hud_update
it_op:  ld      a,(itph)
        cp      2
        jr      nz,it_go
        call    it_first                ; the window starts: the first defence opens itself
        jr      c,it_go
        ld      (itid),a
        ld      a,IM_ITEM
        ld      (itmode),a
        call    it_draw
it_go:  ld      a,(itph)
        or      a
        ret     z
        ld      a,(itmode)
        or      a
        jr      nz,it_m
        ld      a,(evkey)               ; closed: '*' opens
        cp      K_CLR
        jr      z,it_open
        cp      K_ENT                   ; the window's '#': done
        ret     nz
        ld      a,(itph)
        cp      2
        ret     nz
        ld      b,ACT_DONE
        ld      c,0
        jp      actq
it_open: call   it_first
        ret     c                       ; nothing owned
        ld      (itid),a
        ld      a,IM_ITEM
        ld      (itmode),a
        jp      it_draw
it_close: xor   a
        ld      (itmode),a
        jp      hud_update
it_m:   ld      a,(evkey)
        cp      K_CLR
        jr      nz,it_m1
        ld      a,(itmode)              ; (leaving the target: no guidance)
        cp      IM_TARGET
        jr      nz,it_close
        ld      a,$FF
        ld      (guide),a
        ld      (target),a
        jr      it_close
it_m1:  ld      a,(itph)
        cp      2
        jr      nz,it_m2
        ld      a,(evkey)               ; the window: '#' is done and closes
        cp      K_ENT
        jr      nz,it_m2
        ld      b,ACT_DONE
        ld      c,0
        call    actq
        jr      it_close
it_m2:  ld      a,(prvdir)              ; left / right pushed: bit 0 prev (left), 1 next (right)
        cpl
        ld      b,a
        ld      a,(indir)
        and     b
        ld      c,a
        ld      a,(itmode)
        cp      IM_DRIVE
        jp      z,it_drive
        cp      IM_TARGET
        jp      z,it_tgt
        bit     2,c                     ; D_LEFT
        ld      a,0
        jr      nz,it_st
        bit     3,c                     ; D_RIGHT
        jr      z,it_fire
        ld      a,1
it_st:  call    it_step
        jp      it_draw
it_fire: ld     a,(evbtn)
        or      a
        ret     z
        ld      a,(itid)
        cp      I_GUIDE_LAST+1
        jr      nc,it_f2
        ld      a,(itph)                ; guidance: in the window it is only used (the server decides)
        cp      2
        ld      a,(itid)
        jr      z,it_use
        ld      (guide),a
        call    it_firsttgt
        ld      a,IM_TARGET
        ld      (itmode),a
        jp      it_draw
it_f2:  cp      I_FUEL
        jr      nz,it_use
        ld      a,(itph)
        cp      2
        ld      a,(itid)
        jr      z,it_use
        ld      a,IM_DRIVE
        ld      (itmode),a
        jp      it_draw
it_use: ld      (aargs),a
        ld      b,ACT_USE
        ld      c,1
        call    actq
        ld      a,(itid)
        cp      I_CHUTE                 ; these two toggle: the line stays
        jr      z,it_stay
        cp      I_IMPACT_FUSE
        jr      z,it_stay
        jp      it_close
it_stay: jp     it_draw
it_tgt: bit     2,c
        ld      a,0
        jr      nz,it_ts
        bit     3,c
        jr      z,it_tf
        ld      a,1
it_ts:  call    it_tstep
        jp      it_draw
it_tf:  ld      a,(evbtn)
        or      a
        ret     z
        jp      it_close                ; (guide and target stay for the shot)
it_drive: ld    a,(evbtn)
        or      a
        jp      nz,it_close
        ld      a,(indir)
        and     D_LEFT|D_RIGHT
        jr      nz,id1
        ld      (itdrv),a
        ret
id1:    ld      a,(itdrv)
        inc     a
        ld      (itdrv),a
        and     7
        ret     nz
        ld      a,(indir)
        and     D_RIGHT
        ld      a,0                     ; 0 left, 1 right
        jr      z,id2
        inc     a
id2:    ld      (aargs),a
        ld      b,ACT_DRIVE
        ld      c,1
        call    actq
        ret

; it_ok: A = an item id: carry clear when the line may show it and we own one
it_ok:  cp      33
        jr      c,iok_n
        cp      I_DEFCOMP
        jr      z,iok_n
        ld      b,a
        ld      a,(itph)
        cp      2
        ld      a,b
        jr      nz,iok_o
        cp      I_CHUTE                 ; the window: 39 up
        jr      c,iok_n
iok_o:  ld      e,a
        ld      d,0
        ld      hl,ST_V+OFF_INV
        add     hl,de
        call    vget
        or      a
        jr      z,iok_n
        or      a                       ; carry clear
        ret
iok_n:  scf
        ret

; it_first: A = the first item the line may show; carry set when none
it_first:
        ld      c,33
itf1:   ld      a,c
        call    it_ok
        jr      nc,itf2
        inc     c
        ld      a,c
        cp      N_ITEMS
        jr      c,itf1
        scf
        ret
itf2:   ld      a,c
        or      a
        ret

; it_step: A = 0 previous, 1 next: itid moves to the neighbour we own (wrapping 33..47)
it_step: ld     d,a
        ld      c,N_ITEMS-33
        ld      a,(itid)
        ld      e,a
its1:   ld      a,d
        or      a
        ld      a,e
        jr      z,its2
        inc     a                       ; next
        cp      N_ITEMS
        jr      c,its3
        ld      a,33
        jr      its3
its2:   dec     a                       ; previous
        cp      33
        jr      nc,its3
        ld      a,N_ITEMS-1
its3:   ld      e,a
        push    de
        push    bc
        call    it_ok
        pop     bc
        pop     de
        jr      nc,its4
        dec     c
        jr      nz,its1
        ret
its4:   ld      a,e
        ld      (itid),a
        ret

; it_firsttgt / it_tstep: the target seat: another tank on the field (alive), the next / previous
it_firsttgt:
        ld      a,(myseat)
        ld      (target),a              ; (starts at ours: the step finds the next one)
        ld      a,1
it_tstep: ld    d,a
        ld      a,(target)
        ld      c,SEATS
tg1:    ld      b,a
        ld      a,d
        or      a
        ld      a,b
        jr      z,tg2
        inc     a
        cp      SEATS
        jr      c,tg3
        xor     a
        jr      tg3
tg2:    or      a
        jr      nz,tg2a
        ld      a,SEATS
tg2a:   dec     a
tg3:    ld      e,a
        ld      hl,myseat
        cp      (hl)
        jr      z,tg5
        push    de
        push    bc
        call    seat_v
        ld      de,P_KIND
        add     hl,de
        call    vget
        or      a
        jr      z,tg4
        ld      de,P_FLAGS-P_KIND
        add     hl,de
        call    vget
        and     PF_ALIVE
tg4:    pop     bc
        pop     de
        jr      z,tg5
        ld      a,e
        ld      (target),a
        ret
tg5:    ld      a,e
        dec     c
        jr      nz,tg1
        ret

; it_draw: the line on the HUD's last row
it_draw:
        ld      de,hbuf
        ld      a,(itmode)
        cp      IM_TARGET
        jr      z,itd_t
        cp      IM_DRIVE
        jr      z,itd_d
        ld      a,(itid)                ; the item: name, X count, and ON/OFF for the chute and fuse
        push    af
        call    farcall
        defb    2
        defw    itname
        ld      a,' '
        call    hb_ch
        ld      a,'X'
        call    hb_ch
        pop     af
        push    af
        ld      l,a
        ld      h,0
        push    de
        ld      de,ST_V+OFF_INV
        add     hl,de
        call    vget
        pop     de
        call    hb_num3
        pop     af
        ld      c,PF_CHUTE
        cp      I_CHUTE
        jr      z,itd_f
        ld      c,PF_FUSE
        cp      I_IMPACT_FUSE
        jr      nz,itd_e
itd_f:  push    bc
        push    de
        ld      a,(myseat)
        call    seat_v
        ld      de,P_FLAGS
        add     hl,de
        call    vget
        pop     de
        pop     bc
        and     c
        ld      hl,s_on
        jr      nz,itd_f2
        ld      hl,s_off
itd_f2: call    hb_str
        jr      itd_e
itd_t:  ld      hl,s_tgt
        call    hb_str
        ld      a,(target)
        cp      SEATS
        jr      nc,itd_e
        push    de
        call    seat_v
        pop     de
        ld      b,8
itd_t1: call    vget
        or      a
        jr      nz,itd_t2
        ld      a,' '
itd_t2: ld      (de),a
        inc     de
        inc     hl
        djnz    itd_t1
        jr      itd_e
itd_d:  ld      hl,s_drive
        call    hb_str
        ld      hl,ST_V+OFF_INV+I_FUEL
        call    vget
        call    hb_num3
itd_e:  ld      h,d                     ; padded with spaces to 31 cells (the row's last text goes)
        ld      l,e
        ld      a,e
        sub     hbuf & $FF
        ld      b,a
        ld      a,31
        sub     b
        jr      c,itd_e2
        jr      z,itd_e2
        ld      b,a
itd_p:  ld      (hl),' '
        inc     hl
        djnz    itd_p
itd_e2: ld      (hl),0
        ld      hl,hbuf
        ld      de,2*256
        ld      c,$F1                   ; (shown inverse: it's the line you are in)
        jp      hud_at

s_on:   defb    " ON", 0
s_off:  defb    " OFF", 0
s_tgt:  defb    "TARGET ", 0
s_drive: defb   "DRIVE <> FUEL ", 0
