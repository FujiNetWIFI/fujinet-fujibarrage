; main.inc -- page 4: the main loop: our own screens until there is a link,
; then the stream's; the stick, the keyboard, the aim.

LOSTFOR equ 120                 ; frames CONNECTION LOST stays

    include "glocals.inc"       ; L_* (build.sh)
    PAGE_HEAD
    db e_main&0FFh
e_main:
    FARC PG_CTL,K_LOAD
    mov a,r2
    xset KHAVE
    xrl a,#KH_NAME|KH_ROOM      ; the lobby sent us, or a RESET: right on
    jz dial
    jmp title
dial:
    mov r4,#L_DIAL&0FFh
    mov r5,#L_DIAL>>8
    call own
    FARC PG_CTL,C_OPEN
    mov a,r2
    jz noans
    FARC PG_NET,N_INIT
ml_l:                           ; ---- a frame ----
    call frame
    call keys
    FARC PG_PLAY,P_STEP
    call pending
    xget PEND                   ; TO_KEEP: once the mailbox is free
    jz ml_n
    xget NKIND
    jnz ml_n
    mov r1,#DLEFT
    mov a,@r1
    jnz ml_n
    FARC PG_CTL,K_KEEP
    call pe_done
ml_n:
    FARC PG_NET,N_STEP
    xget AIMD
    jz ml_s
    clr a
    movx @r0,a
    xget AIMON
    jz ml_s
    FARC PG_PLAY,P_AIM
ml_s:
    call sound
    xget NEVT
    jz ml_l
    xget NLINK                  ; the link is gone: did anyone ever answer?
    mov r3,a
    FARC PG_CTL,C_CLOSE
    mov a,r3
    jb1 lost                    ; NL_HEARD
noans:
    FARC PG_CTL,C_CLOSE
    mov r4,#L_NOANS&0FFh
    mov r5,#L_NOANS>>8
    call own
    call button
    jmp title
lost:
    mov r4,#L_LOST&0FFh
    mov r5,#L_LOST>>8
    call own
    mov a,#LOSTFOR
    xset HELD
lo_l:
    call frame
    xget HELD
    dec a
    movx @r0,a
    jnz lo_l
    jmp dial

    if $ > 900h
    error "main.inc: page $8"
    endif

; ===========================================================================
    org 0900h
; frame: to the next frame, and its input: KEY, JOY, JOYEV. The keyboard scan
; needs the stretch with no band due; where a picture's bands wait (PLATE)
; they have it, and the keyboard its turn a frame later. Clobbers A, r0-r7, F0.
frame:
    xget PLATE
    jz fr_q
    mov r1,#QEND
    call fr_wait
    FARC PG_PLAY,P_LATE
    mov a,#K_NONE
    xset KEY
    jmp fr_joy
fr_q:
    mov r1,#QUIET
    call fr_wait
    call key_poll
fr_joy:
    call joy_poll
    xget JOY                    ; held: again after REP_FIRST frames, then
    anl a,#J_UP|J_DOWN|J_LEFT|J_RIGHT ; each REP_NEXT
    jz fr_x
    mov r5,a
    xget JOYEV
    anl a,#J_UP|J_DOWN|J_LEFT|J_RIGHT
    jnz fr_arm
    xget REP
    dec a
    movx @r0,a
    jnz fr_x
    mov a,#REP_NEXT
    movx @r0,a
    xget JOYEV
    orl a,r5
    movx @r0,a
fr_x:
    ret
fr_arm:
    mov a,#REP_FIRST
    xset REP
    ret
REP_FIRST equ 18
REP_NEXT  equ 4
fr_wait:
    mov a,@r1
    mov r2,a
fw_l:
    mov a,@r1
    xrl a,r2
    jz fw_l
    ret
    include "input.inc"
    if $ > 0A00h
    error "main.inc: page $9"
    endif

; ===========================================================================
    org 0A00h
; pending: an op that is the main loop's: the display's switch. (The other,
; TO_KEEP, is ml_l's own: the stack has no level to spare.) Clobbers A, r0-r7.
pending:
    xget PEND
    xrl a,#TO_MODE
    jnz pe_x
    mov r1,#OPAT
    mov a,@r1
    FCALL ring_get
    mov r5,a
    FARC PG_TEXT,X_MODE
pe_done:
    clr a
    xset PEND
    mov r1,#OPLEN
    mov a,@r1
    add a,#2
    mov r1,#USED
    add a,@r1
    mov @r1,a
pe_x:
    ret

; act: action r2, its arguments r3-r5, goes out next. One waits at a time: a
; newer one takes its place. Clobbers A, r0.
act:
    mov a,r2
    xset PACT
    mov a,r3
    xset PACT+1
    mov a,r4
    xset PACT+2
    mov a,r5
    xset PACT+3
    ret

; keys: what the keyboard and the stick say. While we aim the stick is ours.
; Clobbers A, r0-r7.
keys:
    xget PACT                   ; the one that waits, once the last is
    jz ky_new                   ; answered
    xget ASTAT
    jnz ky_new
    inc a
    movx @r0,a
    xinc ASEQ
    jnz ky_q
    inc a
    movx @r0,a
ky_q:
    mov r0,#PACT
    mov r1,#AACT
    mov r2,#4
ky_c:
    movx a,@r0
    movx @r1,a
    inc r0
    inc r1
    djnz r2,ky_c
    clr a
    xset PACT
ky_new:
    xget KEY
    mov r3,a
    inc a
    jz ky_stick
    mov r2,#ACT_KEY
    jmp act
ky_stick:
    xget AIMON
    jz ky_menu
    jmp aim
ky_menu:
    xget JOYEV
    jz ky_x
    mov r3,#K_STICK+4           ; the button, else up, right, down, left
    jb4 ky_go
    mov r3,#K_STICK
    jb0 ky_go
    inc r3
    jb3 ky_go
    inc r3
    jb1 ky_go
    inc r3
ky_go:
    mov r2,#ACT_KEY
    jmp act
ky_x:
    ret
    if (J_UP<>1)||(J_RIGHT<>8)||(J_DOWN<>2)||(J_FIRE<>16)
    error "main.inc: the stick's bits"
    endif
    if $ > 0B00h
    error "main.inc: page $A"
    endif

; ===========================================================================
    org 0B00h
; aim: the stick turns the barrel (a degree a frame in the end) and sets the
; power (8 a frame); the button fires. What stands still for a moment is
; told. Clobbers A, r0-r7.
AIM_TELL equ 12
aim:
    xget JOYEV
    jb4 am_fire
    xget JOY
    anl a,#J_UP|J_DOWN|J_LEFT|J_RIGHT
    mov r5,a
    jnz am_held
    xset HELD
    jmp am_tell
am_fire:
    clr a
    xset AIMON
    xset AIMT
    mov r2,#ACT_FIRE
am_say:
    xget ANGLE
    mov r3,a
    xget POWER
    mov r4,a
    xget POWER+1
    mov r5,a
    jmp act
am_tell:
    xget AIMT
    jz am_x
    dec a
    movx @r0,a
    jnz am_x
    xget PACT                   ; (not over a key)
    jnz am_late
    mov r2,#ACT_AIM
    jmp am_say
am_late:
    mov a,#1
    xset AIMT
am_x:
    ret
am_held:
    xget HELD                   ; how far a step goes: r4 degrees, r6 power
    inc a
    jz am_h1
    movx @r0,a
am_h1:
    xget HELD
    mov r4,#1
    mov r6,#1
    dec a
    jz am_go
    add a,#100h-14
    jnc am_x
    mov r3,a
    mov r6,#2
    add a,#100h-30
    jc am_fast
    mov a,r3
    anl a,#1
    mov r4,a
    jmp am_go
am_fast:
    mov r6,#8
am_go:
    mov a,r5
    jb2 am_left
    jb3 am_right
am_v:
    mov a,r5
    jb0 am_up
    jb1 am_down
am_new:
    mov a,#1
    xset AIMD
    mov a,#AIM_TELL
    xset AIMT
    ret
am_left:
    xget ANGLE
    add a,r4
    mov r3,a
    add a,#100h-181
    jnc am_a
    mov r3,#180
am_a:
    mov a,r3
    movx @r0,a
    jmp am_v
am_right:
    mov a,r4
    cpl a
    inc a
    mov r3,a
    xget ANGLE
    add a,r3
    jc am_r
    mov a,r3                    ; (a step of 0 has no carry either)
    jz am_v
    clr a
am_r:
    movx @r0,a
    jmp am_v
am_up:
    xget POWER
    add a,r6
    movx @r0,a
    xget POWER+1
    addc a,#0
    movx @r0,a
    xget MOST                   ; no more than there is
    cpl a
    mov r3,a
    xget POWER
    add a,r3
    xget MOST+1
    cpl a
    mov r3,a
    xget POWER+1
    addc a,r3
    jnc am_new                  ; (POWER - MOST - 1)
    xget MOST
    xset POWER
    xget MOST+1
    xset POWER+1
    jmp am_new
am_down:
    mov a,r6
    cpl a
    inc a
    mov r3,a
    xget POWER
    add a,r3
    movx @r0,a
    xget POWER+1
    addc a,#0FFh
    movx @r0,a
    jc am_new
    clr a
    movx @r0,a
    xset POWER
    jmp am_new
    if $ > 0C00h
    error "main.inc: page $B"
    endif

; ===========================================================================
    org 0C00h
; own: our screen at r5:r4 is played out. Clobbers A, r0-r7.
own:
    mov a,r4
    xset LPOS
    mov a,r5
    xset LPAGE
    clr a
    xset PWAIT
    xset PEND
    xset PLATE
ow_l:
    call ring_has
    jnz ow_f
    FARC PG_TEXT,X_LOCAL
    mov a,r2
    jz ow_x
ow_f:
    call frame
    call sound
    FARC PG_PLAY,P_STEP
    call pending
    jmp ow_l
ow_x:
    ret
ring_has:                       ; A not 0: the ring is not empty
    mov r1,#USED
    mov a,@r1
    mov r1,#HAVE
    xrl a,@r1
    ret

; sound: the cue asked for, or its next step. Clobbers A, r0-r7.
sound:
    xget SNDQ
    jz sn_x
    FARC PG_SND,S_STEP
sn_x:
    ret

; button: until the button, or a key. Clobbers A, r0-r7.
button:
    call frame
    call sound
    call pressed
    jz button
    ret
pressed:                        ; A not 0: the button, or a key
    xget JOYEV
    anl a,#J_FIRE
    jnz sn_x
    xget KEY
    inc a
    ret

    if $ > 0D00h
    error "main.inc: page $C"
    endif

; ===========================================================================
    org 0D00h
; title: our picture and its tune until somebody is there.
title:
    mov r4,#L_TITLE&0FFh
    mov r5,#L_TITLE>>8
    call own
    mov r1,#MODE                ; (its first band is an NTSC console's)
    mov a,@r1
    jb7 ti_pal
    jmp ti_tune
ti_pal:
    mov a,#BAND0&0FFh
    FCALL vh_get
    dec a
    mov r3,a
    mov r2,#BAND0>>8
    mov a,#BAND0&0FFh
    FCALL poke_at
    mov a,r3
    FCALL poke_b
ti_tune:
    FARC PG_SND,S_HOOK
    FARC PG_SND,S_ON
ti_l:
    call frame
    FARC PG_SND,S_PLAY
    call pressed
    jz ti_l
    FARC PG_SND,S_OFF
    mov r5,#0                   ; (the bands leave the tune's code, which is
    FARC PG_TEXT,X_MODE         ; where the stream goes)
    mov a,#CUE_GO+1
    xset SNDQ
    jmp dial
    if $ > 0E00h
    error "main.inc: page $D"
    endif

    PAGE_TAIL
