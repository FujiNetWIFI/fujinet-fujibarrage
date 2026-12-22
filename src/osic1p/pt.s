; pt.s -- the player's sparks and shake on the Challenger 1P: none. A spark
; is a pixel, and a pixel here is a quarter or an eighth of a character:
; the blast's fireball and the flash (field.c) say it. (The Atari's and
; the Apple II's pt.s draw them on the sky.) dsp_shake is the frames of
; shaking the player asks for (OP_SHAKE): kept, and not shown.

        .export _pt_step, _pt_clear, _dsp_shake

.segment "BSS"
_dsp_shake: .res 1

.segment "OVFCODE"

_pt_step:
_pt_clear:
        rts
