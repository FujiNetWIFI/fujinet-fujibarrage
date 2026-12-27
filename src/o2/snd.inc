; snd.inc -- page 6: the sound. A cue is a list of steps, a pattern of the
; chip's 24 bits, its frames, its volume (tools/o2/mksnd.py); SNDQ asks for
; one (a cue + 1), then says which step is next (from NCUES1 on). The vblank
; counts a step's frames down (core.inc snd_vbl), the main loop comes by
; here once a frame.
;
; The title's tune has notes the 24 bits do not hold: see ttune.a48. Here
; are its player and the bytes for the four places that write them.

; ...in the title, where there is no shot (ram.inc):
TNPOS   equ PTRK                ; the next note's place in TUNE
TNLEN   equ PTRK+1                ; rows left of this one
TNFR    equ PTRK+2                ; what is left of the row, a fifth of a jiffy
TNROW   equ PTRK+3                ; rows gone by
TNAGE   equ PTRK+4                ; the note's frames so far
TNKICK  equ PTRK+5                ; the drum's (KICKS: over)
TNIDX   equ PTRK+6                ; the note (0: a rest)
TNVOL   equ PTRK+7                ; the control register for the bytes in TBUF
TNPHL   equ PTRK+8                ; the wave's place, 16 bits a turn
TNPHH   equ PTRK+9
TNODD   equ PTRK+10                ; every other frame
TNSVL   equ PTRK+11
TNSVH   equ PTRK+12
TBUF    equ TXBUF               ; 4 x 4: the next frame's bytes
KICKS   equ 2
GAP1    equ 18                  ; shifts from the first band to the second
GAP2    equ 14                  ; ...to the third
GAP3    equ 22                  ; ...to the vblank
GAP4    equ 11                  ; ...to the first (every other frame one more)
GAP4PAL equ 24
SNDON   equ 0A0h                ; the control register: on, a shift each 4 lines

SVX     equ sv_x&0FFh
TT_JMP  equ 0E4h                ; JMP $7xx
    include "ttsym.inc"         ; TT_*, tt_* (build.sh)

    PAGE_HEAD
    db e_step&0FFh              ; S_STEP: the cue asked for, or its next step
    db e_hook&0FFh              ; S_HOOK: the title's bands go to tt_band
    db e_on&0FFh                ; S_ON: the tune, from its beginning
    db e_play&0FFh              ; S_PLAY: ...a frame of it, right after X_IN
    db e_off&0FFh               ; S_OFF: no tune
e_step:
    mov r1,#SNDCNT
    mov a,@r1
    mov r2,a
    xget SNDQ
    jz st_x
    mov r3,a
    add a,#100h-NCUES1
    jc st_next
    mov a,r3                    ; a new one
    add a,#(CUES-1)&0FFh
    call s9_get
    mov r3,a
    jmp st_load
st_next:
    mov a,r2                    ; the last step's last frame?
    dec a
    jz st_load
    inc a
    jnz st_x
st_load:
    mov a,r3
    add a,#(STEPS-NCUES1)&0FFh
    mov r2,a
    call s9_get
    jz st_end
    mov r4,a                    ; pattern and frames
    inc r3
    mov a,r3
    xset SNDQ
    mov a,r2
    add a,#(CTRLS-STEPS)&0FFh
    call se_get
    mov r5,a                    ; the control register
    mov a,r4
    swap a
    anl a,#0Fh
    mov r2,a
    rl a
    add a,r2
    add a,#PATS&0FFh
    mov r2,a
    mov a,#P1_VDC
    outl p1,a
    mov r0,#vdc_sound0
    mov r3,#3
st_p:
    mov a,r2
    call s9_get
    movx @r0,a
    inc r0
    inc r2
    djnz r3,st_p
    mov r0,#vdc_soundctrl
    dis i                       ; (a vblank between the two would stop it, or
    mov a,r5                    ; never)
    movx @r0,a
    mov a,r4
    anl a,#0Fh
    inc a
    mov r1,#SNDCNT
    mov @r1,a
    en i
    mov a,#P1_MAIN
    outl p1,a
st_x:
    ret
st_end:
    clr a
    xset SNDQ
; hush: no sound; A = 0. Clobbers r0, r1.
hush:
    mov r1,#SNDCNT
    mov @r1,#0
    mov a,#P1_VDC
    outl p1,a
    clr a
    mov r0,#vdc_soundctrl
    movx @r0,a
    mov a,#P1_MAIN
    outl p1,a
    clr a
    ret
e_hook:
    jmp hook
e_on:
    jmp tune_on
e_play:
    jmp play
e_off:
    call hush
    mov r5,#TT_NONE
    call tt_aim
    mov r2,#snd_vbl>>8
    mov a,#snd_vbl&0FFh
    FCALL poke_at
    mov r0,#FN_W_REGDATA
    mov a,#0F2h                 ; (its JB7, as it was)
    movx @r0,a
    mov a,#SVX
    movx @r0,a
    ret
; tt_aim: the bands' bytes go to register r5 on. Clobbers A, r0-r2.
tt_aim:
    mov r2,#(TT_REG+1)>>8
    mov a,#(TT_REG+1)&0FFh
    FCALL poke_at
    mov a,r5
    FCALL poke_b
    ret

    if $ > 900h
    error "snd.inc: page $8 has run out"
    endif

; ===========================================================================
    org 0900h
s9_get:
    movp a,@a
    ret
    include "gcues.inc"         ; CUES, STEPS, PATS

    if $ > 0A00h
    error "snd.inc: page $9 has run out"
    endif

; ===========================================================================
    org 0A00h
; hook: tt_band and the rest into the fixed half, quiet. The picture is off
; or has no bands yet. Clobbers A, r0-r3.
hook:
    mov r2,#RING>>8
    mov a,#RING&0FFh
    FCALL poke_at
    mov r1,#TTUNE&0FFh
    mov r2,#TTUNELEN
    mov r0,#FN_W_REGDATA
hk_l:
    mov a,r1
    movp a,@a
    movx @r0,a
    inc r1
    djnz r2,hk_l
    mov r2,#TI_ROW>>8           ; (what X_ON and X_OFF put back)
    mov a,#TI_ROW&0FFh
    FCALL poke_at
    mov r0,#FN_W_REGDATA
    mov a,#TT_JMP
    movx @r0,a
    mov a,#tt_band&0FFh
    movx @r0,a
    ret
    include "ttune.inc"         ; TTUNE, TTUNELEN (build.sh)

; tune_on: Clobbers A, r0-r5.
tune_on:
    call hush
    xset SNDQ
    mov r0,#TNPOS
    mov r2,#TNSVH+1-TNPOS
to_z:
    movx @r0,a
    inc r0
    djnz r2,to_z
    mov r0,#TBUF
    mov r2,#16
to_b:
    movx @r0,a
    inc r0
    djnz r2,to_b
    mov a,#1
    xset TNLEN
    xset TNFR
    mov a,#0FFh
    xset TNROW
    mov r2,#snd_vbl>>8
    mov a,#snd_vbl&0FFh
    FCALL poke_at
    mov r0,#FN_W_REGDATA
    mov a,#TT_JMP
    movx @r0,a
    mov a,#tt_vbl&0FFh
    movx @r0,a
    mov r5,#vdc_sound0
    jmp to_aim

    if $ > 0B00h
    error "snd.inc: page $A has run out"
    endif

; ===========================================================================
    org 0B00h
to_aim:
    call tt_aim
    mov r1,#SNDCNT              ; the vblank comes by from now on
    mov @r1,#1
    ret

; play: a frame of the tune. The bytes made at the last one go where they are
; written from: the bands' now, the vblank's once it has been (making the
; bands' next ones takes longer than that); then more. Clobbers A, r0-r7.
play:
    mov r2,#TT_BUF>>8
    mov a,#TT_BUF&0FFh
    FCALL poke_at
    mov r1,#TBUF
    mov r2,#12
    mov r0,#FN_W_REGDATA
pl_l:
    movx a,@r1
    movx @r0,a
    inc r1
    djnz r2,pl_l
    xget TNVOL
    mov r2,a
    mov a,#P1_VDC
    outl p1,a
    mov a,r2
    mov r0,#vdc_soundctrl
    movx @r0,a
    mov a,#P1_MAIN
    outl p1,a
    call tick
    call tone                   ; r5:r4, and TNVOL
    xget TNPHL
    mov r2,a
    xget TNPHH
    mov r3,a
    mov r1,#TBUF
    mov r0,#GAP1
    call wave
    mov r0,#GAP2
    call wave
    mov r0,#GAP3
    call wave
    mov a,r2                    ; (r1 at the vblank's)
    xset TNSVL
    mov a,r3
    xset TNSVH
    mov r2,#(TT_BUF+12)>>8
    mov a,#(TT_BUF+12)&0FFh
    FCALL poke_at
    mov r1,#TBUF+12
    mov r0,#FN_W_REGDATA
    movx a,@r1
    movx @r0,a
    inc r1
    movx a,@r1
    movx @r0,a
    inc r1
    movx a,@r1
    movx @r0,a
    mov r1,#TBUF+12
    xget TNSVL
    mov r2,a
    xget TNSVH
    mov r3,a
    mov r6,#GAP4PAL
    mov r0,#MODE
    mov a,@r0
    jb7 pl_gap                  ; MODE_PAL
    xget TNODD
    xrl a,#1
    movx @r0,a
    add a,#GAP4
    mov r6,a
pl_gap:
    mov a,r6
    mov r0,a
    call wave
    mov a,r2
    xset TNPHL
    mov a,r3
    xset TNPHH
    ret

; tick: a frame on: the row, the note, the drum. Clobbers A, r0, r2, r3.
tick:
    mov r3,#100h-5              ; TUNEROW a row
    mov r0,#MODE
    mov a,@r0
    jb7 tk_pal
    jmp tk_1
tk_pal:
    mov r3,#100h-6
tk_1:
    xinc TNAGE
    xget TNKICK
    xrl a,#KICKS
    jz tk_2
    xinc TNKICK
tk_2:
    xget TNFR
    add a,r3
    movx @r0,a
    jz tk_row
    jb7 tk_row
    ret
tk_row:
    add a,#TUNEROW
    movx @r0,a
    xinc TNROW
    anl a,#7
    jnz tk_note                 ; the drum: each 8th row
    xset TNKICK
tk_note:
    xget TNLEN
    dec a
    movx @r0,a
    jnz tk_x
    xset TNAGE
    jmp note
tk_x:
    ret

    if $ > 0C00h
    error "snd.inc: page $B has run out"
    endif

; ===========================================================================
    org 0C00h
; note: the next one: its index and its rows, 4 bits each. (r0's, A's, r2's.)
note:
    xget TNPOS
    add a,#TUNE&0FFh
    call tn_get
    mov r2,a
    xinc TNPOS
    xrl a,#TUNELEN
    jnz nt_1
    mov a,#TUNELOOP             ; round again
    movx @r0,a
nt_1:
    mov a,r2
    anl a,#0Fh
    xset TNLEN
    mov a,r2
    swap a
    anl a,#0Fh
    xset TNIDX
    ret

; tone: r5:r4 = how far the wave goes in a shift, and TNVOL. Clobbers A, r0,
; r2.
tone:
    xget TNKICK
    mov r2,a
    xrl a,#KICKS
    jz tn_note
    mov a,r2                    ; the drum: two frames, over the note
    jz tn_k0
    mov r5,#KICK1>>8
    mov r4,#KICK1&0FFh
    mov a,#SNDON|11
    jmp tn_vol
tn_k0:
    mov r5,#KICK0>>8
    mov r4,#KICK0&0FFh
    mov a,#SNDON|13
    jmp tn_vol
tn_note:
    xget TNIDX
    jz tn_vol                   ; a rest
    mov r2,a
    add a,#(INCL-1)&0FFh
    call tn_get
    mov r4,a
    mov a,r2
    add a,#(INCH-1)&0FFh
    call tn_get
    mov r5,a
    xget TNAGE                  ; quieter as it goes on
    clr c
    rrc a
    clr c
    rrc a
    cpl a
    add a,#12+1
    mov r2,a
    add a,#100h-6
    jc tn_v
    mov r2,#6
tn_v:
    mov a,r2
    orl a,#SNDON
tn_vol:
    xset TNVOL
    ret
tn_get:
    movp a,@a
    ret
    include "gtune.inc"         ; TUNE, TUNELEN, INCL, INCH, KICK0, KICK1

    if $ > 0D00h
    error "snd.inc: page $C has run out"
    endif

; ===========================================================================
    org 0D00h
; wave: the wave's next 24 bits, from its place r3:r2 on, to the three bytes
; at r1, the last byte's lowest bit first; then its place r0 shifts on, and
; r1 four bytes. Clobbers A, r0, r6, r7. 14 cycles a bit.
wave:
    inc r1                      ; the last byte first
    inc r1
wv_b:
    mov r7,#8
wv_l:
    mov a,r2
    add a,r4
    mov r2,a
    mov a,r3
    addc a,r5
    mov r3,a
    rlc a
    mov a,r6
    rrc a
    mov r6,a
    djnz r0,wv_n
    mov r0,#TNSVL               ; so far to the next write
    mov a,r2
    movx @r0,a
    inc r0
    mov a,r3
    movx @r0,a
    mov r0,#0
wv_n:
    djnz r7,wv_l
    mov a,r6
    movx @r1,a
    mov a,r1
    anl a,#3
    jz wv_x
    dec r1
    jmp wv_b
wv_x:
    mov a,r1
    add a,#4
    mov r1,a
    mov r0,#TNSVL
    movx a,@r0
    mov r2,a
    inc r0
    movx a,@r0
    mov r3,a
    ret

    if $ > 0E00h
    error "snd.inc: page $D has run out"
    endif

    org 0E00h
se_get:
    movp a,@a
    ret
    include "gctrl.inc"         ; CTRLS

    PAGE_TAIL
