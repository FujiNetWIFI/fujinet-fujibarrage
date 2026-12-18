; stubs.asm -- M0's FAR stub (what tools/zx/mkfar.py writes for the game)
        SECTION code_user
        PUBLIC  _far_magic
        EXTERN  far_tramp, _far_magic_far
_far_magic:
        call    far_tramp
        defb    $D0
        defw    _far_magic_far

; (the game's keyboard scan, isr.asm calls it each frame: none here)
        PUBLIC  kb_frame
kb_frame:
        ret
