; spike0.asm -- the VRAM field's first spike: Graphics II set up, the field
; cleared, then NOPS random plots/swaps in a 32 x 16 window (so many runs hold
; sky, dirt and fire), the VDP guard watching. Built with -DSKYK=n -DDIRTK=n
; -DNOPS=n by tools/coleco/spike.sh; tools/coleco/spikecheck.py replays the
; same xorshift in Python and compares every run of the VRAM.
        org     $8000
        defb    $55, $AA
        defw    0, 0, 0, 0
        defw    start
        defs    $21 - $0C, 0
        jp      nmi
start:  di
        ld      sp,$7400
        call    vdp_init
        ld      a,SKYK
        ld      b,DIRTK
        call    fld_setup
        call    fld_clear
        ld      a,$C0                   ; the display on, no interrupt
        out     ($BF),a
        ld      a,$81
        out     ($BF),a
        ld      a,$FF
        ld      (sy_cy),a
        IFDEF   ELLT
        ; ELLT: NOPS random ellipses (centre, radii, mode, value), the clipped ones too
        ld      hl,$ACE1
        ld      (rng),hl
        ld      bc,NOPS
el_lp:  push    bc
        call    rnd
        ld      a,l                     ; ex = r & 255 (the right side clips)
        ld      (ex),a
        xor     a
        ld      (ex+1),a
        ld      a,h                     ; ey = 8 + (r >> 8 & 127)
        and     127
        add     a,8
        ld      (ey),a
        xor     a
        ld      (ey+1),a
        call    rnd
        ld      a,l                     ; erx = 3 + (r & 31)
        and     31
        add     a,3
        ld      (erx),a
        ld      a,h                     ; ery = 3 + (r >> 8 & 31)
        and     31
        add     a,3
        ld      (ery),a
        call    rnd
        ld      a,l                     ; emode = r & 3 (3 -> 0)
        and     3
        cp      3
        jr      c,el_m
        xor     a
el_m:   ld      (emode),a
        ld      a,h                     ; fv = 1 + (r >> 8 & 3) % 3
        and     3
        cp      3
        jr      c,el_v
        xor     a
el_v:   inc     a
        ld      (fv),a
        call    fld_ellipse
        call    c3_sweep
        pop     bc
        dec     bc
        ld      a,b
        or      c
        jr      nz,el_lp
        IFDEF   COLT
        ld      hl,coldata              ; then a settle over what the ellipses left
        ld      (fent),hl
        ld      hl,FX0
        ld      (fx),hl
        ld      a,NCOLS
        ld      (fncols),a
        call    fld_cols
        call    c3_sweep
        ENDIF
        ld      a,$AA
        ld      (done),a
        halt
        ENDIF
        IFDEF   BENCH
        ; BENCH 1: NOPS x (plot DIRT, plot SKY) on plain runs; BENCH 2: the run holds
        ; sky, dirt and fire, NOPS x (plot SKY, plot DIRT) at a third pixel; BENCH 3: get
        ld      hl,100
        ld      (fx),hl
        ld      hl,64
        ld      (fy),hl
        IF      BENCH = 2
        ld      a,PX_DIRT
        ld      (fv),a
        call    fld_plot
        ld      hl,101
        ld      (fx),hl
        ld      a,PX_FX
        ld      (fv),a
        call    fld_plot
        ld      hl,102
        ld      (fx),hl
        ENDIF
        ld      a,$AB
        ld      (done),a                ; the loop starts here (cycles marker)
        ld      bc,NOPS
bn_lp:  push    bc
        IF      BENCH = 3
        call    fld_get
        call    fld_get
        ELSE
        ld      a,PX_DIRT
        ld      (fv),a
        call    fld_plot
        ld      a,PX_SKY
        ld      (fv),a
        call    fld_plot
        ENDIF
        pop     bc
        dec     bc
        ld      a,b
        or      c
        jr      nz,bn_lp
        ld      a,$AA
        ld      (done),a
        halt
        ENDIF
        ld      hl,$ACE1                ; xorshift16
        ld      (rng),hl
        ld      bc,NOPS
sp_lp:  push    bc
        call    rnd
        ld      a,l                     ; x = 96 + (r & 31)
        and     31
        add     a,96
        ld      (fx),a
        xor     a
        ld      (fx+1),a
        ld      a,h                     ; y = 60 + (r >> 8 & 15)
        and     15
        add     a,60
        ld      (fy),a
        xor     a
        ld      (fy+1),a
        call    rnd
        ld      a,l                     ; kind = r & 3
        and     3
        jr      nz,sp_k1
        ld      a,PX_SKY
        jr      sp_plot
sp_k1:  cp      1
        jr      nz,sp_k2
        ld      a,PX_DIRT
        jr      sp_plot
sp_k2:  cp      2
        jr      nz,sp_swap
        ld      a,PX_FX
sp_plot:
        ld      (fv),a
        call    fld_plot
        jr      sp_next
sp_swap:
        ld      a,l                     ; fold = 1 + (r >> 2 & 3) % 3
        rrca
        rrca
        and     3
        cp      3
        jr      c,sp_f
        xor     a
sp_f:   inc     a
        ld      (fold),a
        ld      a,l                     ; fv = 1 + (r >> 4 & 3) % 3
        rrca
        rrca
        rrca
        rrca
        and     3
        cp      3
        jr      c,sp_v
        xor     a
sp_v:   inc     a
        ld      (fv),a
        call    fld_swap
sp_next:
        pop     bc
        dec     bc
        ld      a,b
        or      c
        jr      nz,sp_lp
        ld      a,$AA
        ld      (done),a
        halt

; rnd: xorshift16 (7, 9, 8) -> HL: s ^= s << 7; s ^= s >> 9; s ^= s << 8
rnd:    ld      hl,(rng)
        ld      a,h                     ; t = s << 7 (D:E)
        rrca
        ld      a,l
        rra
        ld      d,a
        ld      a,0
        rra
        ld      e,a
        ld      a,h
        xor     d
        ld      h,a
        ld      a,l
        xor     e
        ld      l,a
        ld      a,h                     ; s ^= s >> 9
        srl     a
        xor     l
        ld      l,a
        ld      a,h                     ; s ^= s << 8
        xor     l
        ld      h,a
        ld      (rng),hl
        ret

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

nmi:    retn

        IFDEF   COLT
        INCLUDE "coldata.inc"
        ENDIF

        INCLUDE "vfld.asm"

        defc    rng = $7040
        defc    done = $7042
