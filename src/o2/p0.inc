; p0.inc -- page 0: the boot. The console set up (the VDC, RAM, PAL or not).

    PAGE_HEAD
    db e_boot&0FFh              ; entry 0: the boot (core.inc start)
e_boot:
    jmp boot

boot:
    call vdc_reset
    call ram_clear
    FARC PG_TEXT,X_FIX          ; (a RESET leaves the cartridge as it was)
    call ints_on
    call pal_check
    call pal_fix
    GOTO PG_MAIN,0

; ram_clear: external RAM from TMP0 on to 0, KLAST and KEY to none, internal
; RAM $20-$3C to 0. Clobbers A, r0, r2.
ram_clear:
    mov r0,#0
    mov r2,#80h
    clr a
rcx_l:
    movx @r0,a
    inc r0
    djnz r2,rcx_l
    mov a,#0FFh
    mov r0,#KLAST
    movx @r0,a
    mov r0,#KEY
    movx @r0,a
    mov r0,#020h
    mov r2,#SNDCNT+1-020h
    clr a
rci_l:
    mov @r0,a
    inc r0
    djnz r2,rci_l
    mov r0,#ODIRTY
    mov @r0,#OD_ALL
    ret

; pal_check: a PAL console: its frame is a third longer, so a frame of a
; tight loop counts more passes -- with the vblank and the bands running, as
; they always are. The count is left in TMP1:TMP2 (low, high).
; Clobbers A, r0-r6.
pal_check:
    call fw_boot                ; (a frame to settle)
    call fw_boot
    mov r1,#FRAMES
    mov a,@r1
    mov r2,a
    mov r4,#0
    mov r5,#0
pc_w:                           ; to a frame's start
    mov a,@r1
    xrl a,r2
    jz pc_w
    mov a,@r1
    mov r2,a
pc_l:                           ; 8 cycles a pass
    inc r4
    mov a,r4
    jnz pc_n
    inc r5
pc_n:
    mov a,@r1
    xrl a,r2
    jz pc_l
    mov r0,#TMP1
    mov a,r4
    movx @r0,a
    inc r0
    mov a,r5
    movx @r0,a
    mov a,r4                    ; PALPASS or more: PAL
    add a,#(10000h-PALPASS)&0FFh
    mov a,r5
    addc a,#(10000h-PALPASS)>>8
    jnc pc_x
    mov r1,#MODE
    mov a,@r1
    orl a,#MODE_PAL
    mov @r1,a
pc_x:
    ret

; pal_fix: a PAL console's line is longer in cycles and its counter one line
; ahead: the band interrupt goes by way of its two delays, and the first
; band's count is one less. Clobbers A, r0-r2.
pal_fix:
    mov r1,#MODE
    mov a,@r1
    jb7 pf_go
    ret
pf_go:
    mov r2,#TI_P1>>8
    mov a,#TI_P1&0FFh
    FCALL poke_at
    mov a,#(pal_a>>8)<<5|4      ; JMP
    FCALL poke_b
    mov a,#pal_a&0FFh
    FCALL poke_b
    mov r2,#TI_ON>>8
    mov a,#TI_ON&0FFh
    FCALL poke_at
    mov a,#(pal_b>>8)<<5|4
    FCALL poke_b
    mov a,#pal_b&0FFh
    FCALL poke_b
    ret

; fw_boot: until the next vblank. Clobbers A, r1, r2.
fw_boot:
    mov r1,#FRAMES
    mov a,@r1
    mov r2,a
fb_l:
    mov a,@r1
    xrl a,r2
    jz fb_l
    ret

ints_on:
    clr a
    mov t,a
    strt cnt
    en tcnti
    en i
    ret

    if $ > 900h
    error "page 0's page $8 has run out"
    endif

    org 900h
    include "vdcreset.inc"

    PAGE_TAIL
