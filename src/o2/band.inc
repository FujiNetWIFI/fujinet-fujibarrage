; band.inc -- the fixed half's page $4: the vectors and the changes on the
; way down the picture.
;
; The 8048 holds A11 at 0 for a whole interrupt routine, so interrupt code
; and every table it reads with MOVP sit in the fixed half ($400-$7FF), each
; table in the 256-byte page of the code that reads it. The fixed half is
; cartridge RAM: the main program writes it through POKE (core.inc poke_at,
; poke_b) and never touches the VDC's object registers itself (sprite shapes
; aside: the VDC takes those with the display on).
;
; The interrupts own register bank 1. Between two bands r0 and r1 stay at
; the colour and the control register, r2-r4 hold what the next band needs
; and r5 its place in BANDS; P1 is saved in r6, A in r7. The BIOS's keyboard
; scan uses the same bank: frame_sync says when it may.
;
; The counter ticks as each line begins and interrupts when it runs over;
; the change is written in the blank at that line's end, so it shows from
; the line after. The interrupt is recognised at the end of an instruction
; and a line is 22.75 cycles (PAL 25.2), so a write lands within some three
; cycles; the blank has 4.4. So whatever shows is one write to the colour
; register: a grid in the background's own dim colour is not seen, and a
; load hides it so, turns it off, loads it, turns it on, and shows it with a
; second colour four lines later.
;
; A band is four bytes:
;   256 - the lines to the next band (0: the last)
;   the colour register (a load's: background and grid alike)
;   a load: the colour register four lines on
;   else 0, or BAND_END: the field's end: the words' first row, or BAND_ROW:
;   their second
;   a load: the place of its ten columns; else 0
;
; At the field's end the grid stays on (a strip of solid ground, its row 6)
; while the foreground is off and the quads become words.

    org 400h
    jmp start                   ; $400 reset
    jmp vbl_isr                 ; $402 external IRQ: the VDC's vblank
; tim_isr, $404: a band is due. (The BIOS has two more vectors at $406 and
; $408, for its own vblank and its game select: neither is used.) The colour
; is written 17 cycles after the interrupt, on PAL 19 (TI_P1 jumps to pal_a).
tim_isr:
    sel rb1
    mov r7,a
    mov a,t
    add a,r2
    mov t,a
    in a,p1
    mov r6,a
TI_P1:
    mov a,#P1_VDC
    outl p1,a
    mov a,r3
    movx @r0,a                  ; ---- this shows
ti_did:
    mov a,r5
    inc r5
    movp a,@a
    jz ti_noload
    mov r3,a                    ; a load: 90 cycles from write to write, of
    mov a,#CTL_FG               ; the 91 of four lines
    movx @r1,a                  ; the grid off: its registers open
    mov r0,#vdc_gridv0
    rept COLS-1
    mov a,r3
    movp a,@a
    movx @r0,a
    inc r0
    inc r3
    endm
    mov a,r3
    movp a,@a
    movx @r0,a
TI_ON:
    mov a,#CTL_PIC              ; (PAL: jumps to pal_b, for 10 more)
ti_on2:
    movx @r1,a                  ; on again, not seen yet
    mov r0,#vdc_color
    mov a,r4
    movx @r0,a                  ; ---- and this
; ti_next: the next band's bytes into their registers, and out.
ti_next:
    mov a,r5
    movp a,@a
    mov r2,a
    inc r5
    mov a,r5
    movp a,@a
    mov r3,a
    inc r5
    mov a,r5
    movp a,@a
    mov r4,a
    inc r5
    mov a,r6
    outl p1,a
    mov a,r7
    retr
ti_noload:
    mov a,r4
    jz ti_next
    jb0 ti_end
TI_ROW:                         ; (a text screen: jumps to tx_band)
    clr a                       ; BAND_ROW
    movx @r1,a
    mov r1,#QUIET
    inc @r1
    mov r1,#WORDS2&0FFh
    call quad_write
    mov r1,#vdc_control
    mov a,#CTL_FG
    jmp ti_words
ti_end:                         ; BAND_END
    mov a,#CTL_GRID
    movx @r1,a
    mov r1,#QEND
    inc @r1
    mov r1,#WORDS1&0FFh
    call quad_write
    mov r1,#vdc_control
    mov a,#CTL_PIC
ti_words:
    movx @r1,a
    mov r0,#vdc_color
    jmp ti_next

pal_a:
    mov a,#P1_VDC
    outl p1,a
    mov a,r3
    movx @r0,a
    jmp ti_did
pal_b:
    mov r3,#PALB
    djnz r3,$
    mov a,#CTL_PIC
    jmp ti_on2
PALB    equ 1

; The last three are always there; the field's are the ones just before them,
; so a field with fewer begins further down (vbl.inc VB_BANDS).
    if $ > 400h+LOADS_AT-28
    error "band.inc: no room before the bands"
    endif
    org 400h+LOADS_AT-28        ; (the server's o2term/model.go says so too)
BANDS:
    db 4*NPIC dup (0)
BANDEND:
    db 100h-(L_BASE-L_END),0,BAND_END,0
    db 100h-(L_ROW-L_BASE),0,0,0
    db 0,0,BAND_ROW,0
LOADS:                          ; the grid's columns, ten a load (row 0's
    db COLS*NLOADS dup (0)      ; are GRID0, vbl.inc)
    if (LOADS&0FFh<>LOADS_AT)||(BANDEND&0FFh<>BANDEND_AT)
    error "band.inc: model.go's places"
    endif

; p4_get: A = byte A of this page (by FCALL).
p4_get:
    movp a,@a
    ret
ROOM:                           ; the room we sit in and our name, as HELLO
    db ROOM_LEN dup (0)         ; has them: NUL padded, one after the other
MYNAME:
    db NAME_LEN dup (0)
P4_END:

    if $ > 500h
    error "page $4 has left the page"
    endif
