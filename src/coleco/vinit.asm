; vdp_init: Graphics II, 16K, display blank, the identity name table
vdp_init:
        ld      hl,vregs
        ld      b,8
        ld      c,0
vi_r:   ld      a,(hl)
        out     ($BF),a
        ld      a,c
        or      $80
        out     ($BF),a
        inc     hl
        inc     c
        call    vd
        djnz    vi_r
        ld      a,0                     ; the name table at 1800h
        out     ($BF),a
        ld      a,$18 | $40
        out     ($BF),a
        ld      de,768
        ld      c,0
vi_n:   ld      a,c
        out     ($BE),a
        call    vd
        inc     c
        dec     de
        ld      a,d
        or      e
        jr      nz,vi_n
        ld      a,0                     ; the first sprite off
        out     ($BF),a
        ld      a,$1B | $40
        out     ($BF),a
        ld      a,$D0
        out     ($BE),a
        ret
vregs:  defb    $02, $80, $06, $FF, $03, $36, $03, $01

