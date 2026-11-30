; aim.asm -- our turn: the disc aims, FIRE shoots (src/play.c's aim on the Arcadia's rules).
; Left / right: the angle (0 right .. 90 up .. 180 left; left turns it up) by 1, then 2 after
; 16 frames held, then 5 after 46. Up / down: the power (0-1000) in steps five times as big.
; '#': the next weapon we own. FIRE: ACT_FIRE(angle, power LE, weapon, I_NONE, NO_SEAT). The
; aim is sent (ACT_AIM) every 8 frames while it changes, so the others see the barrel move; the
; HUD follows the local values at once.

        defc    NWEAPONS = 33

; aim_tick: every frame the field is up
aim_tick:
        ld      a,(fieldon)
        or      a
        ret     z
        ld      a,(itmode)              ; the items line has the disc and FIRE
        or      a
        ret     nz
        ld      hl,ST_V+OFF_PHASE       ; our turn: the aim phase, the turn ours
        call    vget
        cp      PH_AIM
        jp      nz,at_no
        ld      hl,ST_V+OFF_TURN
        call    vget
        ld      hl,myseat
        cp      (hl)
        jp      nz,at_no
        ld      a,(wasmine)
        or      a
        jr      nz,at_go
        ld      a,(myseat)              ; a new turn: the aim from our record
        call    getseat
        ld      a,(sbuf+P_ANGLE)
        ld      (aima),a
        ld      hl,(sbuf+P_POWER)
        ld      (aimp),hl
        ld      a,(sbuf+P_WEAPON)
        ld      (aimw),a
        xor     a
        ld      (aimh),a
        ld      (aimt),a
        ld      (aimd),a
        inc     a
        ld      (wasmine),a
        ld      a,UI_TURN               ; (it is our turn)
        ld      b,0
        call    sndq
at_go:  ld      a,(indir)
        and     D_LEFT|D_RIGHT|D_UP|D_DOWN
        jr      nz,at_h
        ld      (aimh),a                ; nothing held
        jp      at_k
at_h:   ld      a,(aimh)
        inc     a
        jr      z,at_h2
        ld      (aimh),a
at_h2:  ld      a,(aimh)                ; acts on the first frame, then from the 16th on
        cp      1
        jr      z,at_act
        cp      16
        jp      c,at_k
at_act: ld      b,1                     ; the step by how long it has been held
        ld      a,(aimh)
        cp      16
        jr      c,at_s
        ld      b,2
        cp      46
        jr      c,at_s
        ld      b,5
at_s:   ld      a,(indir)
        and     D_LEFT
        jr      z,at_r
        ld      a,(aima)                ; left: up toward 180
        add     a,b
        cp      181
        jr      c,at_ls
        ld      a,180
at_ls:  ld      (aima),a
        ld      a,1
        ld      (aimd),a
at_r:   ld      a,(indir)
        and     D_RIGHT
        jr      z,at_u
        ld      a,(aima)                ; right: down toward 0
        sub     b
        jr      nc,at_rs
        xor     a
at_rs:  ld      (aima),a
        ld      a,1
        ld      (aimd),a
at_u:   ld      a,b                     ; the power's step: 5 b
        add     a,a
        add     a,a
        add     a,b
        ld      e,a
        ld      d,0
        ld      a,(indir)
        and     D_UP
        jr      z,at_d
        ld      hl,(aimp)
        add     hl,de
        ld      de,1001
        or      a
        sbc     hl,de
        add     hl,de
        jr      c,at_us
        ld      hl,1000
at_us:  ld      (aimp),hl
        ld      a,1
        ld      (aimd),a
        jp      at_k
at_d:   ld      a,(indir)
        and     D_DOWN
        jp      z,at_k
        ld      hl,(aimp)
        or      a
        sbc     hl,de
        jr      nc,at_ds
        ld      hl,0
at_ds:  ld      (aimp),hl
        ld      a,1
        ld      (aimd),a
at_k:   ld      a,(aimd)                ; a changed aim: told every 8 frames, and shown
        or      a
        jr      z,at_f
        ld      hl,aimt
        inc     (hl)
        ld      a,(hl)
        cp      8
        jr      c,at_f
        xor     a
        ld      (aimt),a
        ld      (aimd),a
        call    aim_send
        call    hud_update
at_f:   ld      a,(evkey)               ; '#': the next weapon we own
        cp      K_ENT
        jr      nz,at_fire
        ld      a,(aimw)
        ld      b,NWEAPONS
at_w1:  inc     a
        cp      NWEAPONS
        jr      c,at_w2
        xor     a
at_w2:  ld      c,a
        or      a
        jr      z,at_own                ; (the first weapon is always ours)
        ld      l,a
        ld      h,0
        ld      de,ST_V+OFF_INV
        add     hl,de
        call    vget
        or      a
        jr      nz,at_own
        ld      a,c
        djnz    at_w1
        jr      at_fire
at_own: ld      a,c
        ld      (aimw),a
        ld      (aargs),a
        ld      b,ACT_WEAPON
        ld      c,1
        call    actq
        ld      a,UI_SELECT
        ld      b,0
        call    sndq
        call    hud_update
at_fire: ld     a,(evbtn)               ; FIRE
        or      a
        ret     z
        call    aim_fire
        ret
at_no:  xor     a
        ld      (wasmine),a
        ret

; aim_send: ACT_AIM(angle, power LE)
aim_send:
        ld      a,(aima)
        ld      (aargs),a
        ld      hl,(aimp)
        ld      a,l
        ld      (aargs+1),a
        ld      a,h
        ld      (aargs+2),a
        ld      b,ACT_AIM
        ld      c,3
        jp      actq

; aim_fire: ACT_FIRE(angle, power LE, weapon, I_NONE, NO_SEAT)
aim_fire:
        ld      a,(aima)
        ld      (aargs),a
        ld      hl,(aimp)
        ld      a,l
        ld      (aargs+1),a
        ld      a,h
        ld      (aargs+2),a
        ld      a,(aimw)
        ld      (aargs+3),a
        ld      a,(guide)
        ld      (aargs+4),a
        ld      a,(target)
        ld      (aargs+5),a
        ld      b,ACT_FIRE
        ld      c,6
        call    actq
        ld      a,I_NONE                ; (spent)
        ld      (guide),a
        ld      a,NO_SEAT
        ld      (target),a
        xor     a
        ld      (wasmine),a             ; (the turn is spent)
        ret
