; vbl.inc -- the fixed half's page $6: the vblank, the sprites.

    org 600h
SPRTAB:                         ; the sprites: Y, X, attribute (the barrel,
    db 12 dup (0)               ; two shells, the fireball)
BAND0:                          ; the counter's first load, and row 0's
    db (100h+1-L_END)&0FFh,0    ; colours
GRID0:                          ; ...and its grid's columns
    db COLS dup (0)
; vbl_isr: once a frame, from line 242: everything the top of the picture
; needs, by line 24. Then the bands (band.inc) take over.
vbl_isr:
    sel rb1
    mov r7,a
    in a,p1
    mov r6,a
    mov a,#P1_VDC
    outl p1,a
    mov r0,#vdc_status
    movx a,@r0                  ; reading the status drops the IRQ
    mov r0,#vdc_control
    clr a
    movx @r0,a                  ; objects and grid off: the registers open
    mov r1,#SNDCNT
    mov a,@r1
    jz vb_q
    call snd_vbl
vb_q:
    mov r1,#FRAMES
    inc @r1
    mov r1,#BAND0&0FFh
    mov a,r1
    movp a,@a
    mov t,a
    inc r1
    mov a,r1
    movp a,@a
    mov r0,#vdc_color
    movx @r0,a
    inc r1
    mov r0,#vdc_gridv0
    mov r2,#COLS/2
    call copy_pairs
VB_QUAD:                        ; (a text screen: its first row, tx_quads)
    mov r1,#QUADS&0FFh
    call quad_write
    call spr_write
    mov r1,#ODIRTY              ; the singles, a group a frame
    mov a,@r1
    jz vb_on
    jb0 vb_one
    anl a,#(~OD_TWO)&0FFh
    mov @r1,a
    mov r1,#(SINGLES+2*NSING)&0FFh
    mov r0,#vdc_char0+2*NSING
    jmp vb_sing
vb_one:
    anl a,#(~OD_ONE)&0FFh
    mov @r1,a
    mov r1,#SINGLES&0FFh
    mov r0,#vdc_char0
vb_sing:
    mov r2,#NSING               ; (six of them)
    call sing_write
vb_on:
    mov r0,#vdc_color           ; as the bands want them
    mov r1,#vdc_control
VB_CTL:
    mov a,#CTL_OFF              ; (poked: CTL_PIC when there is a picture)
    movx @r1,a
VB_BANDS:
    mov r5,#BANDEND&0FFh        ; (...and the first band's place)
    jmp ti_next                 ; its bytes, and out

; spr_write: the four sprites' registers. Clobbers A, r0-r2.
spr_write:
    mov r1,#SPRTAB&0FFh
    mov r0,#vdc_spr0_ctrl
    mov r2,#4
sw_l:
    rept 3
    mov a,r1
    movp a,@a
    movx @r0,a
    inc r0
    inc r1
    endm
    inc r0
    djnz r2,sw_l
    ret

; copy_pairs: r2 pairs of bytes from offset r1 of this page into the VDC's
; from r0. 16 cycles a pair. Clobbers A, r0-r2.
copy_pairs:
    rept 2
    mov a,r1
    movp a,@a
    movx @r0,a
    inc r0
    inc r1
    endm
    djnz r2,copy_pairs
    ret

; vh_get: A = byte A of this page (by FCALL).
vh_get:
    movp a,@a
    ret
; tx_band: a text screen's band (TI_ROW jumps here): its next row of letters
; into the quads. r4 is the row's place in page $5 (over.a48).
tx_band:
    clr a
    movx @r1,a
    mov a,r4
    xrl a,#TXROW*TXROWS
    jnz tb_go                   ; the last?
    mov r1,#QUIET
    inc @r1
tb_go:
    mov a,r4
    mov r1,a
    call 500h                   ; tx_quads
    mov r1,#vdc_control
    mov a,#CTL_FG
    jmp ti_words
KEYBUF:                         ; an appkey on its way back (ctl.inc)
    db KEYLEN dup (0)
P6_END:

    if $ > 700h
    error "page $6 has left the page"
    endif
