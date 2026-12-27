; play.inc -- page 2: what plays the stream, by farcall (P_*): the ops
; (docs/PROTOCOL.md, "The Odyssey 2's stream"), two shells in flight.

STEPMAX equ 6                   ; the most frames a step makes up for
STEPBYTES equ 24                ; an op more while fewer bytes were done

    PAGE_HEAD
    db e_step&0FFh              ; P_STEP: the frames gone by, and what is due
    db e_late&0FFh              ; P_LATE: a picture's bands, the field over
    db e_aim&0FFh               ; P_AIM: the barrel and its two numbers
e_late:
    jmp late
e_aim:
    jmp aim_draw
e_step:
    mov r1,#FRAMES              ; frames since the last step
    mov a,@r1
    mov r2,a
    xget PSEEN
    xch a,r2
    movx @r0,a
    xch a,r2
    cpl a
    inc a
    add a,r2
    mov r2,a
    add a,#100h-STEPMAX
    jnc ps_1
    mov r2,#STEPMAX
ps_1:
    mov a,r2
    mov r1,#PLEFT
    mov @r1,a
    jz ps_ops
    mov r1,#PTRK
    mov r3,#0
    call shell
    mov r1,#PTRK+TRKLEN
    mov r3,#1
    call shell
    xget PWAIT
    jz ps_ops
    cpl a                       ; PLEFT - PWAIT: what is over goes on
    inc a
    mov r1,#PLEFT
    add a,@r1
    jc ps_over
    cpl a
    inc a
    movx @r0,a
    ret
ps_over:
    mov @r1,a
    clr a
    movx @r0,a
ps_ops:
    mov r1,#BUDG
    mov @r1,#STEPBYTES
ps_l:
    xget PWAIT
    jnz ps_x
    xget PLATE
    jnz ps_x
    xget PEND
    jnz ps_x
    mov r1,#BUDG
    mov a,@r1
    jb7 ps_x
    mov r1,#USED                ; how much there is
    mov a,@r1
    mov r2,a
    cpl a
    inc a
    mov r1,#HAVE
    add a,@r1
    jz ps_x
    mov r3,a
    mov a,r2
    FCALL ring_get
    mov r4,a
    jb7 ps_wait
    mov a,r2
    inc a
    FCALL ring_get
    add a,#2
    mov r5,a                    ; the op's bytes, all told
    dec a
    cpl a
    add a,r3
    jnc ps_x                    ; (not whole yet)
ps_go:
    mov a,r2
    add a,#2
    mov r1,#OPAT
    mov @r1,a
    mov r1,#OPLEN
    mov a,r5
    add a,#100h-2
    mov @r1,a
    mov r1,#BUDG
    mov a,r5
    cpl a
    inc a
    add a,@r1
    mov @r1,a
    mov a,r4
    add a,#jtab&0FFh
    jmpp @a
ps_x:
    ret
ps_wait:                        ; so many frames, less those already gone
    mov r1,#USED
    inc @r1
    mov r1,#PLEFT
    mov a,r4
    anl a,#7Fh                  ; (one less than they are)
    cpl a
    add a,@r1
    jc pw_gone
    cpl a
    inc a
    xset PWAIT
    clr a
    mov @r1,a
    ret
pw_gone:
    mov @r1,a
    jmp ps_l
jtab:                           ; (TO_*: from 1 on)
    db ps_x&0FFh, o_pic&0FFh, o_row&0FFh, o_main&0FFh, o_fly&0FFh, o_show&0FFh, o_sound&0FFh, o_aim&0FFh, o_main&0FFh
o_pic:
    jmp op_pic
o_row:
    jmp op_row
o_main:
    jmp op_main
o_fly:
    jmp op_fly
o_show:
    jmp op_show
o_sound:
    jmp op_sound
o_aim:
    jmp op_aim
    if $ > 900h
    error "play.inc: page $8"
    endif

; ===========================================================================
    org 0900h
op_done:                        ; the op is done
    mov r1,#OPLEN
    mov a,@r1
    add a,#2
    mov r1,#USED
    add a,@r1
    mov @r1,a
    jmp ps_l
op_main:                        ; the main loop's: it says when it is done
    mov a,r4
    xset PEND
    ret
op_sound:
    mov r1,#OPAT
    mov a,@r1
    FCALL ring_get
    inc a                       ; (0: none)
    xset SNDQ
    jmp op_done
op_aim:
    mov r1,#OPLEN
    mov a,@r1
    jz oa_off
    mov r3,a
    mov r1,#OPAT
    mov a,@r1
    mov r4,a
    mov r1,#AIMOP
    call ring_x
    mov a,#1
    xset AIMD
    mov a,#1
oa_off:
    xset AIMON
    jmp op_done
op_fly:                         ; slot, then its bytes as PTRK has them
    mov r1,#OPAT
    mov a,@r1
    mov r4,a
    FCALL ring_get
    mov r1,#PTRK
    jz of_1
    mov r1,#PTRK+TRKLEN
of_1:
    mov r5,a
    mov a,r1
    mov r6,a
    inc r4
    mov r3,#TRKLEN
    call ring_x
    mov a,r5
    inc a
    mov r3,a
    mov r4,#SH_SHELL
    call shape
    mov a,r6
    mov r1,a
    mov a,r5
    mov r3,a
    call shell_at
    jmp op_done
op_show:                        ; sprite, y, x, attribute, shape
    mov r1,#OPAT
    mov a,@r1
    mov r5,a
    FCALL ring_get
    mov r3,a
    mov a,r5
    add a,#4
    FCALL ring_get
    mov r4,a
    mov a,r3
    mov r6,a
    call shape
    mov a,r6
    call spr_poke
    mov a,r5
    inc a
    mov r1,a
    mov r2,#3
    FCALL ring_poke
    jmp op_done

; ring_x: r3 bytes from the ring's place r4 on to external RAM r1. Clobbers
; A, r1, r3, r4.
ring_x:
    mov a,r4
    FCALL ring_get
    movx @r1,a
    inc r1
    inc r4
    djnz r3,ring_x
    ret

; spr_poke: POKE at sprite A's bytes in SPRTAB. Clobbers A, r0-r2.
spr_poke:
    mov r2,a
    rl a
    add a,r2
    add a,#SPRTAB&0FFh
    mov r2,#SPRTAB>>8
    FCALL poke_at
    ret

; shape: shape r4 into sprite r3 (the chip takes it with the display on).
; Clobbers A, r0-r4.
shape:
    mov a,r4
    rl a
    rl a
    rl a
    mov r1,a
    mov a,r3
    rl a
    rl a
    rl a
    add a,#vdc_spr0_shape
    mov r0,a
    jmp shape_b

    if $ > 0A00h
    error "play.inc: page $9"
    endif

; ===========================================================================
    org 0A00h
; op_pic: runs of where, count, bytes. Those the vblank reads go in now;
; the bands and the display's switch wait for the field's end (late).
op_pic:
    mov r1,#OPAT
    mov a,@r1
    mov r5,a                    ; r5 where in the ring
    mov r1,#OPLEN
    add a,@r1
    mov r6,a                    ; r6 its end
    mov r7,#0                   ; singles among them?
oq_l:
    mov a,r5
    xrl a,r6
    jz oq_early
    call run_head               ; r3 where, r4 count
    mov a,r3
    add a,#100h-AT_SINGLES
    jnc oq_late
    mov a,r3
    add a,#100h-AT_BEGIN
    jc oq_late
    mov a,r3
    add a,#100h-AT_FIRST
    jc oq_first
    mov a,r3
    add a,#100h-AT_QUADS
    jc oq_five
    mov r7,#OD_ALL
oq_five:
    mov a,r3                    ; SINGLES, QUADS: page $5 from 0 on
    add a,#100h-AT_SINGLES
    mov r2,#SINGLES>>8
    jmp oq_put
oq_first:
    add a,#BAND0&0FFh
    mov r2,#BAND0>>8
oq_put:
    call run_put
    jmp oq_l
oq_late:
    mov a,r5
    add a,#100h-2
    xset PLAT
    mov a,#1
    xset PLATE
    call oq_dirty
    ret
oq_early:
    call oq_dirty
    jmp op_done
oq_dirty:
    mov a,r7
    jz oq_x
    mov r1,#ODIRTY
    mov @r1,a
oq_x:
    ret

; run_head: a run's place r3 and count r4 at r5, r5 past them. Clobbers A.
run_head:
    mov a,r5
    inc r5
    FCALL ring_get
    mov r3,a
    mov a,r5
    inc r5
    FCALL ring_get
    mov r4,a
    ret
; run_put: r4 bytes from r5 on to page r2, offset A. Clobbers A, r0-r2.
run_put:
    FCALL poke_at
    mov a,r5
    mov r1,a
    mov a,r4
    mov r2,a
    add a,r5
    mov r5,a
    FCALL ring_poke
    ret

; late: the runs that waited, then the op is done. The display's last band
; of the field has gone by; the next frame's first is a vblank away.
late:
    mov r1,#OPAT
    mov a,@r1
    mov r1,#OPLEN
    add a,@r1
    mov r6,a
    xget PLAT
    mov r5,a
la_l:
    mov a,r5
    xrl a,r6
    jz la_x
    call run_head
    mov a,r3
    add a,#100h-AT_BEGIN
    jc la_begin
    mov a,r3
    add a,#BANDS&0FFh
    mov r2,#BANDS>>8
    call run_put
    jmp la_l
la_begin:                       ; the vblank's two instructions
    jnz la_2
    mov r2,#(VB_CTL+1)>>8
    mov a,#(VB_CTL+1)&0FFh
    call la_one
    djnz r4,la_2
    jmp la_l
la_2:
    mov r2,#(VB_BANDS+1)>>8
    mov a,#(VB_BANDS+1)&0FFh
    call la_one
    jmp la_l
la_one:
    FCALL poke_at
    mov a,r5
    inc r5
    FCALL ring_get
    FCALL poke_b
    ret
la_x:
    clr a
    xset PLATE
    mov r1,#OPLEN
    mov a,@r1
    add a,#2
    mov r1,#USED
    add a,@r1
    mov @r1,a
    ret
    if (SINGLES<>500h)||(QUADS<>SINGLES+AT_QUADS-AT_SINGLES)||(LOADS<>BANDS+AT_LOADS)
    error "play.inc: the tables' places"
    endif
    if $ > 0B00h
    error "play.inc: page $A"
    endif

; ===========================================================================
    org 0B00h
; shell: the shell at r1 (external RAM: x's place 24 bits, speed 24, pull 16;
; y's; frames left; attribute), sprite r3 + 1, goes on by PLEFT frames.
; Clobbers A, r0-r7.
shell:
    mov a,r1
    mov r6,a
    add a,#TRKLEN-2
    mov r0,a
    movx a,@r0
    jnz sl_go
    ret
sl_go:
    mov r4,a                    ; frames left
    mov a,r3
    mov r7,a
    mov r0,#PLEFT
    mov a,@r0
    mov r5,a
sl_l:
    dec r4
    mov a,r4
    jz sl_put
    mov a,r6
    mov r1,a
    call axis
    call axis
    djnz r5,sl_l
sl_put:
    mov a,r6
    add a,#TRKLEN-2
    mov r0,a
    mov a,r4
    movx @r0,a
    mov a,r6
    mov r1,a
    mov a,r7
    mov r3,a
; shell_at: the shell at r1 shown as sprite r3 + 1, or hidden: its flight is
; over, or it is off the field. Clobbers A, r0-r4.
shell_at:
    mov a,r1
    mov r4,a
    mov a,r3
    inc a
    call spr_poke
    mov a,r4
    add a,#TRKLEN-2
    mov r0,a
    movx a,@r0
    jz sa_off
    mov a,r4
    mov r1,a
    call pix
    jc sa_off
    mov r3,a
    add a,#100h-160
    jc sa_off
    mov a,r4
    add a,#8
    mov r1,a
    call pix
    jc sa_off
    mov r2,a
    add a,#100h-144
    jc sa_off
    mov a,r2
    add a,#Y_PIC-2
    mov r0,#FN_W_REGDATA
    movx @r0,a
    mov a,r3
    add a,#X_PIC-1
    movx @r0,a
    mov a,r4
    add a,#TRKLEN-1
    mov r1,a
    movx a,@r1
    movx @r0,a
    ret
sa_off:
    mov r0,#FN_W_REGDATA
    mov a,#SPR_OFF
    movx @r0,a
    ret

; pix: A = the pixel of the axis at r1 (its bits 12-19); a carry: it is not
; one. Clobbers r0-r2.
pix:
    inc r1
    movx a,@r1
    swap a
    anl a,#0Fh
    mov r2,a
    inc r1
    movx a,@r1
    swap a
    mov r0,a
    anl a,#0Fh
    add a,#0FFh                 ; (bits 20-23: a carry unless they are 0)
    mov a,r0
    anl a,#0F0h
    orl a,r2
    ret

; axis: the axis at r1 one frame on, and r1 past it. Clobbers A, r0, r2, r3.
axis:
    mov a,r1
    mov r0,a                    ; r0 the place, r1 the speed
    add a,#3
    mov r1,a
    movx a,@r1
    mov r2,a
    movx a,@r0
    add a,r2
    movx @r0,a
    inc r0
    inc r1
    movx a,@r1
    mov r2,a
    movx a,@r0
    addc a,r2
    movx @r0,a
    inc r0
    inc r1
    movx a,@r1
    mov r2,a
    movx a,@r0
    addc a,r2
    movx @r0,a
    inc r0                      ; r0 the speed, r1 the pull
    inc r1
    movx a,@r1
    mov r2,a
    movx a,@r0
    add a,r2
    movx @r0,a
    inc r0
    inc r1
    movx a,@r1
    mov r2,a
    movx a,@r0
    addc a,r2
    movx @r0,a
    inc r0
    inc r1
    mov a,r2
    jb7 ax_neg
    movx a,@r0
    addc a,#0
    movx @r0,a
    ret
ax_neg:
    movx a,@r0
    addc a,#0FFh
    movx @r0,a
    ret
    if $ > 0C00h
    error "play.inc: page $B"
    endif

; ===========================================================================
    org 0C00h
; op_row: row, column, ink (a control byte's), glyphs.
op_row:
    mov r1,#OPAT
    mov a,@r1
    mov r5,a
    FCALL ring_get
    call row_at
    inc r5
    mov a,r5
    FCALL ring_get
    mov r3,a                    ; r3 the column
    inc r5
    mov a,r5
    FCALL ring_get
    mov r1,a
    xset TMP1                   ; the ink
    inc r5
    mov r1,#OPLEN
    mov a,@r1
    add a,#100h-3
    mov r6,a                    ; r6 how many
or_l:
    mov a,r5
    FCALL ring_get
    call glyph_put
    inc r3
    inc r5
    djnz r6,or_l
    jmp op_done

; row_at: row A: r4 = its first byte in page $5, r7 = 256 less half its line.
; Clobbers r0-r2.
row_at:
    mov r2,a
    xget TXTM
    jz ra_f
    mov a,r2                    ; a text screen: 32 bytes a row
    inc a
    swap a
    mov r2,a
    add a,#100h-4
    cpl a
    inc a
    mov r7,a
    mov a,r2
    rl a
    mov r4,a
    ret
ra_f:
    mov a,r2
    jnz ra_2
    mov r4,#(WORDS1+2)&0FFh
    mov r7,#100h-(L_BASE+2)/2
    ret
ra_2:
    mov r4,#(WORDS2+2)&0FFh
    mov r7,#100h-(L_BASE+32)/2
    ret

; glyph_put: glyph A at column r3 of row_at's row, in TMP1's ink. The
; pointer: the glyph times 8 less half the line, 9 bits, the last in the
; control byte. Clobbers A, r0-r2.
glyph_put:
    xset TMP0
    xget TXTM
    jnz gp_t
    mov a,r3
    add a,#fcols&0FFh
    jmp gp_c
gp_t:
    mov a,r3
    add a,#tcols&0FFh
gp_c:
    movp a,@a
    add a,r4
    mov r2,#5
    FCALL poke_at
    xget TMP0
    rl a
    rl a
    rl a
    mov r1,a
    anl a,#1
    mov r2,a                    ; bit 5 of it
    mov a,r1
    anl a,#0F8h
    add a,r7
    jc gp_1
    xch a,r2
    xrl a,#1
    xch a,r2
gp_1:
    mov r1,a
    xget TMP1
    orl a,r2
    mov r2,a
    mov r0,#FN_W_REGDATA
    mov a,r1
    movx @r0,a
    mov a,r2
    movx @r0,a
    ret
; A column's place in its row: the quads take every other letter; the words'
; have their Y and X between them.
fcols:  db 0,10,2,12,4,14,6,16,20,30,22,32,24,34,26,36
tcols:  db 0,8,2,10,4,12,6,14,16,24,18,26,20,28,22,30

    if (WORDS2<>WORDS1+40)||(L_ROW<>L_BASE+16)
    error "play.inc: the words' rows"
    endif
    if $ > 0D00h
    error "play.inc: page $C"
    endif

; ===========================================================================
    org 0D00h
shape_b:                        ; (r1 the shape's place, r0 the sprite's)
    mov a,r1
    add a,#SHAPES&0FFh
    mov r1,a
    mov a,#P1_VDC
    outl p1,a
    mov r2,#8
sb_l:
    mov a,r1
    movp a,@a
    movx @r0,a
    inc r0
    inc r1
    djnz r2,sb_l
    mov a,#P1_MAIN
    outl p1,a
    ret
    include "gshape.inc"        ; SHAPES
    if $ > 0E00h
    error "play.inc: page $D"
    endif

; ===========================================================================
    org 0E00h
; aim_draw: the barrel at ANGLE (sprite 0), "A" and "P"'s numbers. Clobbers
; A, r0-r7.
aim_draw:
    xget ANGLE                  ; the shape: (angle + 5) / 10
    add a,#5
    mov r4,#0
ad_d:
    add a,#100h-10
    jnc ad_q
    inc r4
    jmp ad_d
ad_q:
    mov a,r4
    mov r5,a
    mov r3,#0
    call shape
    clr a
    call spr_poke
    xget AIMY
    FCALL poke_b
    xget AIMX
    mov r1,a
    mov a,r5
    add a,#100h-10
    mov a,r1
    jnc ad_x
    add a,#100h-7               ; (to the left: its right side at the tank)
ad_x:
    FCALL poke_b
    xget AIMAT
    FCALL poke_b
    clr a
    call row_at
    mov a,#0Eh                  ; white
    xset TMP1
    mov r3,#1
    xget ANGLE
    mov r5,a
    mov r6,#0
    call num3
    mov r3,#6
    xget POWER
    mov r5,a
    xget POWER+1
    mov r6,a
; num4: r6:r5 in four columns from r3 on; num3: in three. Clobbers A, r0-r3,
; r5, r6, F0.
num4:
    clr f0
    mov r1,#(1000)&0FFh
    mov r2,#1000>>8
    call digit
    jmp nu_3
num3:
    clr f0
nu_3:
    mov r1,#100
    mov r2,#0
    call digit
    mov r1,#10
    mov r2,#0
    call digit
    mov a,r5
    jmp glyph_n
digit:                          ; r6:r5 over r2:r1, a blank before the first
    mov a,r2
    mov r0,a
    mov r2,#0
dg_l:
    mov a,r1
    cpl a
    inc a
    add a,r5
    mov r7,a
    mov a,r0
    cpl a
    addc a,r6
    jnc dg_x                    ; it does not go any more
    mov r6,a
    mov a,r7
    mov r5,a
    inc r2
    jmp dg_l
dg_x:
    mov r7,#100h-(L_BASE+2)/2   ; (row_at's)
    mov a,r2
    jnz dg_put
    jf0 dg_put
    mov a,#12                   ; the blank glyph
    jmp glyph_n
dg_put:
    clr f0
    cpl f0
    mov a,r2
glyph_n:
    call glyph_put
    inc r3
    ret
    if $ > 0F00h
    error "play.inc: page $E"
    endif

    PAGE_TAIL
