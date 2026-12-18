; slot.asm -- the sound's writes, in the time NIRVANA+ gives its last two
; sprites (unused: src/zxspectrum/nirvana.asm.m4 calls nv_slot in their place).
;
; The engine's interrupt draws its sprites in the top border, where the race
; for rows 1-20 can't start yet: their time is the engine's whatever they do.
; nv_slot takes it for the chip, so the program's time never pays for it:
; every path through it takes exactly the two sprites' 3452 T less the call's
; 17 and the jr's 12 after it: 3423 T, its RET included. (Its time is the top
; border's, all of it uncontended: nothing in it waits for the ULA.)
;
;   sl_kind 0  nothing (a 48K with no burst this frame)
;           1  the beeper: a tone, the speaker toggled every sl_hp passes of
;              90 T, 22 passes (1980 T: FujiBlast's 2000-T burst, at the pitch
;              of its P/16 passes of 45 T)
;           2  the beeper: a noise, 9 random toggles ~215 T apart
;           3  the AY: registers 0-10 from sl_reg
;
; src/zxspectrum/ay.asm sets them in the frame's hook (snd_frame); the plain
; interrupt (the engine off) calls nv_slot too, untimed.

        SECTION code_user

        PUBLIC  _nv_slot, sl_kind, sl_hp, sl_bc, sl_reg
        PUBLIC  _sl_kind, _sl_hp, _sl_bc, _sl_reg   ; (C's names: the engine test's)

        defc    SL_PASSES = 22
        defc    SL_NOISES = 9

_nv_slot:                               ; (the dispatch: 77 T; each path 3346 T, RET included)
        ld      a,(sl_kind)             ; 13
        add     a,a                     ; 4
        ld      l,a                     ; 4
        ld      h,0                     ; 7
        ld      de,sl_tab               ; 10
        add     hl,de                   ; 11
        ld      a,(hl)                  ; 7
        inc     hl                      ; 6
        ld      h,(hl)                  ; 7
        ld      l,a                     ; 4
        jp      (hl)                    ; 4

; nothing: 7 + 3323 + 6 + 10
sl_none:
        ld      b,0                     ; 7
        djnz    ASMPC                   ; 256 passes: 3323
        inc     hl                      ; 6
        ret                             ; 10

; the AY's registers 0-10: 20 + 11 x 55 = 625; then 7 + 2686 + 18 + 10
sl_ay:  ld      hl,sl_reg               ; 10
        ld      de,$00BF                ; 10 (D the register, E BFh)
        ld      bc,$FFFD                ; 10
        out     (c),d                   ; 12
        ld      b,e                     ; 4
        ld      a,(hl)                  ; 7
        out     (c),a                   ; 12
        inc     hl                      ; 6
        inc     d                       ; 4
        ld      bc,$FFFD
        out     (c),d
        ld      b,e
        ld      a,(hl)
        out     (c),a
        inc     hl
        inc     d
        ld      bc,$FFFD
        out     (c),d
        ld      b,e
        ld      a,(hl)
        out     (c),a
        inc     hl
        inc     d
        ld      bc,$FFFD
        out     (c),d
        ld      b,e
        ld      a,(hl)
        out     (c),a
        inc     hl
        inc     d
        ld      bc,$FFFD
        out     (c),d
        ld      b,e
        ld      a,(hl)
        out     (c),a
        inc     hl
        inc     d
        ld      bc,$FFFD
        out     (c),d
        ld      b,e
        ld      a,(hl)
        out     (c),a
        inc     hl
        inc     d
        ld      bc,$FFFD
        out     (c),d
        ld      b,e
        ld      a,(hl)
        out     (c),a
        inc     hl
        inc     d
        ld      bc,$FFFD
        out     (c),d
        ld      b,e
        ld      a,(hl)
        out     (c),a
        inc     hl
        inc     d
        ld      bc,$FFFD
        out     (c),d
        ld      b,e
        ld      a,(hl)
        out     (c),a
        inc     hl
        inc     d
        ld      bc,$FFFD
        out     (c),d
        ld      b,e
        ld      a,(hl)
        out     (c),a
        inc     hl
        inc     d
        ld      bc,$FFFD
        out     (c),d
        ld      b,e
        ld      a,(hl)
        out     (c),a
        inc     hl
        inc     d
        ld      b,207                   ; 7
        djnz    ASMPC                   ; 2686
        nop                             ; 4
        ld      a,0                     ; 7
        ld      a,0                     ; 7
        ret                             ; 10

; a tone: 40 + 22 x 90 + 5; then 7 + 1295 + 9 + 10
sl_tone:
        ld      a,(sl_bc)               ; 13: the border's colour
        ld      c,a                     ; 4
        ld      hl,(sl_hp)              ; 16
        ld      b,SL_PASSES             ; 7
st_l:   ld      a,0                     ; 7 (a pass: 90 T either way)
        ld      a,0                     ; 7
        dec     hl                      ; 6
        ld      a,h                     ; 4
        or      l                       ; 4
        jr      nz,st_w                 ; 12 / 7
        ld      hl,(sl_hp)              ; 16
        ld      a,c                     ; 4
        xor     $10                     ; 7
        ld      c,a                     ; 4
        out     ($FE),a                 ; 11
        djnz    st_l                    ; 13 / 8
        jp      st_x                    ; 10
st_w:   ld      a,(sl_hp)               ; 13
        ld      a,(sl_hp)               ; 13
        ld      a,0                     ; 7
        nop                             ; 4
        djnz    st_l                    ; 13 / 8
        jp      st_x                    ; 10
st_x:   ld      b,100                   ; 7
        djnz    ASMPC                   ; 1295
        ld      a,r                     ; 9
        ret                             ; 10

; a noise: 40 + 9 x 215 - 5 + 16; then 7 + 1334 + 9 + 10
sl_noise:
        ld      a,(sl_bc)               ; 13
        ld      c,a                     ; 4
        ld      b,SL_NOISES             ; 7
        ld      hl,(sl_rnd)             ; 16
sn_l:   ld      a,h                     ; xorshift: 56
        rra
        ld      a,l
        rra
        xor     h
        ld      h,a
        ld      a,l
        rra
        ld      a,h
        rra
        xor     l
        ld      l,a
        xor     h
        ld      h,a
        and     $10                     ; 7: the speaker, at random
        xor     c                       ; 4
        ld      c,a                     ; 4
        ld      a,l                     ; 4: k = 1-4
        and     3                       ; 7
        inc     a                       ; 4
        ld      e,a                     ; 4
sn_d1:  dec     a                       ; 16k - 5
        jr      nz,sn_d1
        ld      a,c                     ; 4
        out     ($FE),a                 ; 11
        ld      a,6                     ; 7
        sub     e                       ; 4: 6 - k
sn_d2:  dec     a                       ; 16(6 - k) - 5
        jr      nz,sn_d2
        djnz    sn_l                    ; 13 / 8
        ld      (sl_rnd),hl             ; 16
        ld      b,103                   ; 7
        djnz    ASMPC                   ; 1334
        ld      a,r                     ; 9
        ret                             ; 10

sl_tab: defw    sl_none, sl_tone, sl_noise, sl_ay

        SECTION data_user
sl_rnd: defw    $ACE1

        SECTION bss_user
_sl_kind:
sl_kind:        defs    1               ; the path (0 nothing)
_sl_bc:
sl_bc:          defs    1               ; the beeper's: the border's colour
_sl_hp:
sl_hp:          defs    2               ; the tone's half period, passes
_sl_reg:
sl_reg:         defs    11              ; the AY's registers 0-10
