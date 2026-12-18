; count.asm -- uint16_t et_count(void): passes of 35 T-states from now until the
; next frame's interrupt has run (zx_tick set): the free time is about 35 times it.
        SECTION code_user
        PUBLIC  _et_count
        EXTERN  _zx_tick
_et_count:
        ld      hl,0
ec_l:   inc     hl              ; 6
        ld      a,(_zx_tick)    ; 13
        or      a               ; 4
        jr      z,ec_l          ; 12
        ret
