; text.inc -- page 5: the two displays, by farcall (X_*), and the screens we
; have ourselves (LOCAL). FujiNet Golf's.
;
; A text screen is the four quads set down seven times (as the words under
; the field are, twice), 14 lines of letters and 18 to write the next row in.
; Its rows live in page $5 in place of the field's characters, with their own
; writer (over.a48), and the bands' and the vblank's code is turned to it by
; the bytes of txtpat; picpat turns it back. While that is done the
; interrupts are off and the screen is empty, about a frame.

    PAGE_HEAD
    db e_mode&0FFh              ; X_MODE: the display r5: 1 the field's, 0 a
                                ; text screen: empty, nothing in flight
    db e_fix&0FFh               ; X_FIX: the field's, the interrupts still off
    db e_local&0FFh             ; X_LOCAL: the next chunk of LPAGE's screen
e_mode:                         ; into the ring: r2 its bytes (0: no more)
    jmp mode
e_local:
    jmp local
e_fix:                          ; no characters,
    clr a
    xset TXTM
    mov r2,#5
    FCALL poke_at
    mov r2,#FIX5AT
    mov r0,#FN_W_REGDATA
    mov a,#SPR_OFF
xf_o:
    movx @r0,a
    djnz r2,xf_o
    mov r1,#FIX5&0FFh           ; ...the empty words and the code again
    mov r2,#100h-FIX5AT
    call copyA
    mov r2,#BANDS>>8            ; no bands in the field, the three under it
    mov a,#BANDS&0FFh
    FCALL poke_at
    mov r2,#4*NPIC
    mov r0,#FN_W_REGDATA
    clr a
xf_b:
    movx @r0,a
    djnz r2,xf_b
    mov r1,#ENDB&0FFh
    mov r2,#12
    call copyA
    mov r1,#ODIRTY
    mov @r1,#OD_ALL
    mov r3,#(100h+1-L_END)&0FFh
    mov r4,#picpat&0FFh
    jmp hooks

mode:
    clr a
    xset AIMON
    xset PLATE
    xset PTRK+TRKLEN-2
    xset PTRK+2*TRKLEN-2
    call dark
    mov a,r5
    jz mo_t
    call e_fix
    jmp light
mo_t:
    call text_on
    jmp light

; dark: the interrupts off, the screen empty. Clobbers A, r0.
dark:
    dis i
    dis tcnti
    mov a,#P1_VDC
    outl p1,a
    mov r0,#vdc_control
    clr a
    movx @r0,a
    mov r0,#vdc_color
    movx @r0,a
    mov a,#P1_MAIN
    outl p1,a
    ret
    if $ > 900h
    error "text.inc: page $8"
    endif

; ===========================================================================
    org 0900h
text_on:
    mov a,#1
    xset TXTM
    mov a,#P1_VDC               ; what no frame writes: the singles off, the
    outl p1,a                   ; quads' places across
    mov r0,#vdc_char0
    mov r2,#NSING
xo_s:
    mov a,#SPR_OFF
    movx @r0,a
    mov a,r0
    add a,#4
    mov r0,a
    djnz r2,xo_s
    mov r0,#vdc_quad0+1
    mov r1,#qx&0FFh
    mov r2,#4
xo_q:
    mov a,r1
    movp a,@a
    movx @r0,a
    inc r1
    mov a,r0
    add a,#10h
    mov r0,a
    djnz r2,xo_q
    mov a,#P1_MAIN
    outl p1,a
    mov r2,#5                   ; page $5: the writer,
    clr a
    FCALL poke_at
    mov r1,#OVER&0FFh
    mov r2,#OVERLEN
    call copyA
    mov r3,#OVERLEN             ; (up to the rows)
xo_p:
    mov a,r3
    xrl a,#TXROW
    jz xo_rows
    clr a
    movx @r0,a
    inc r3
    jmp xo_p
xo_rows:
    mov r3,#TXROWS              ; ...the rows, of spaces
    mov r5,#(12*8-(TXROW-8)/2)&0FFh
    mov r4,#0Eh
xo_r:
    mov r2,#16
xo_c:
    mov a,r5
    movx @r0,a
    mov a,r4
    movx @r0,a
    djnz r2,xo_c
    mov a,r5
    add a,#100h-TXROW/2
    mov r5,a
    jc xo_n
    mov r4,#0Fh                 ; (the pointer's bit 8)
xo_n:
    djnz r3,xo_r
    mov r2,#BANDS>>8            ; the bands
    mov a,#BANDS&0FFh
    FCALL poke_at
    mov r0,#FN_W_REGDATA
    mov r3,#2*TXROW
xo_b:
    mov a,r3                    ; the last: no more of them
    xrl a,#TXROWS*TXROW
    jz xo_b1
    mov a,#100h-TXROW
xo_b1:
    movx @r0,a
    clr a
    movx @r0,a
    mov a,r3
    movx @r0,a
    clr a
    movx @r0,a
    mov a,r3
    add a,#TXROW
    mov r3,a
    jnz xo_b
    mov r1,#ODIRTY
    mov @r1,#0
    mov r3,#(100h+1-L_TX)&0FFh
    mov r4,#txtpat&0FFh
    jmp hooks
qx: db X_PIC+16, X_PIC+24, X_PIC+80, X_PIC+88

    if (Y_PIC<>TXROW-8)||((TXROWS+1)*TXROW<>100h)||(NPIC*4+12<>TXROWS*4)
    error "text.inc: over.a48's rows"
    endif

; local: Clobbers A, r0-r7.
local:
    xget LPOS
    mov r4,a
    call l_get
    mov r2,a
    jz lo_x
    inc a
    jnz lo_go
    xinc LPAGE                  ; 0FFh: on the next page
    mov a,#3
    xset LPOS
    jmp local
lo_go:
    mov a,r2
    mov r5,a
    mov r2,#RING>>8
    mov a,#RING&0FFh
    FCALL poke_at
    mov r1,#USED
    mov @r1,#0
    mov r1,#HAVE
    mov a,r5
    mov @r1,a
    mov r3,a
lo_l:
    inc r4
    call l_get
    FCALL poke_b
    djnz r3,lo_l
    inc r4
    mov a,r4
    xset LPOS
lo_x:
    ret
l_get:                          ; A = byte r4 of page LPAGE's. (r0's, A's.)
    xget LPAGE
    jz lg_0
    dec a
    jz lg_1
    mov a,r4
    jmp LG2
lg_1:
    mov a,r4
    jmp LG1
lg_0:
    mov a,r4
    jmp LG0
    if $ > 0A00h
    error "text.inc: page $9"
    endif

; ===========================================================================
    org 0A00h
; copyA: r2 bytes from offset r1 of this page to POKE; r0 is left at its
; register. Clobbers A, r0-r2.
copyA:
    mov r0,#FN_W_REGDATA
cy_l:
    mov a,r1
    movp a,@a
    movx @r0,a
    inc r1
    djnz r2,cy_l
    ret
ENDB:                           ; (band.inc BANDEND)
    db 100h-(L_BASE-L_END),0,BAND_END,0
    db 100h-(L_ROW-L_BASE),0,0,0
    db 0,0,BAND_ROW,0
    include "over.inc"          ; OVER, OVERLEN (build.sh)
    include "fix5.inc"          ; FIX5, from FIX5AT on (build.sh)
    if $ > 0B00h
    error "text.inc: page $A"
    endif

; ===========================================================================
    org 0B00h
; hooks: the bytes of the interrupts' code that pick a display, from the
; table at offset r4 of this page (a page, an offset, a byte; a 0 ends it);
; BAND0's first load, r3; the sprites off. Clobbers A, r0-r5.
hooks:
    mov a,r4
    movp a,@a
    jz hk_x
    mov r2,a
    inc r4
    mov a,r4
    movp a,@a
    FCALL poke_at
    inc r4
    mov a,r4
    movp a,@a
    mov r0,#FN_W_REGDATA
    movx @r0,a
    inc r4
    jmp hooks
hk_x:
    mov r2,#BAND0>>8
    mov a,#BAND0&0FFh
    FCALL poke_at
    mov r1,#MODE                ; (a PAL console's counter is a line ahead)
    mov a,@r1
    jb7 hk_pal
    jmp hk_put
hk_pal:
    dec r3
hk_put:
    mov r0,#FN_W_REGDATA
    mov a,r3
    movx @r0,a
    clr a
    movx @r0,a
    mov r2,#SPRTAB>>8
    mov a,#SPRTAB&0FFh
    FCALL poke_at
    mov r0,#FN_W_REGDATA
    mov r2,#12
    mov a,#SPR_OFF
hk_s:
    movx @r0,a
    djnz r2,hk_s
    ret

; light: the interrupts again, the bands' from the next vblank on. Clobbers
; A, r0-r2.
light:
    mov a,#P1_VDC               ; (a vblank that waits would come now, in the
    outl p1,a                   ; middle of a frame: dropped)
    mov r0,#vdc_status
    movx a,@r0
    mov a,#P1_MAIN
    outl p1,a
    mov r1,#FRAMES
    mov a,@r1
    mov r2,a
    en i
li_l:
    mov a,@r1
    xrl a,r2
    jz li_l
    en tcnti
    ret

TXBAND  equ tx_band&0FFh        ; (bytes of code, not of a jump table)
QUADWR  equ quad_write&0FFh
SVXAT   equ sv_x&0FFh
SVBLAT  equ snd_vbl&0FFh
txtpat:
    db VB_QUAD>>8, (VB_QUAD+1)&0FFh, TXROW
    db VB_QUAD>>8, (VB_QUAD+3)&0FFh, 0 ; (tx_quads)
    db VB_CTL>>8, (VB_CTL+1)&0FFh, CTL_FG
    db VB_BANDS>>8, (VB_BANDS+1)&0FFh, BANDS&0FFh
    db TI_ROW>>8, TI_ROW&0FFh, (tx_band>>8)<<5|4 ; JMP
    db TI_ROW>>8, (TI_ROW+1)&0FFh, TXBAND
    db 0
picpat:
    db VB_QUAD>>8, (VB_QUAD+1)&0FFh, QUADS&0FFh
    db VB_QUAD>>8, (VB_QUAD+3)&0FFh, QUADWR
    db VB_CTL>>8, (VB_CTL+1)&0FFh, CTL_OFF
    db VB_BANDS>>8, (VB_BANDS+1)&0FFh, BANDEND&0FFh
    db TI_ROW>>8, TI_ROW&0FFh, 27h ; CLR A
    db TI_ROW>>8, (TI_ROW+1)&0FFh, 91h ; MOVX @R1,A
    db snd_vbl>>8, SVBLAT, 0F2h ; its JB7 (a RESET in the title's tune)
    db snd_vbl>>8, SVBLAT+1, SVXAT
    db 0
pats_end:
    if $ > 0C00h
    error "text.inc: page $B"
    endif

    include "glocal.inc"        ; pages $C-$E: LG0-LG2, L_*
    PAGE_TAIL
