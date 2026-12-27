; objs.inc -- the fixed half's page $5: the characters, as the registers
; want them, and what writes them there. VDC selected, foreground off.

    org 500h
SINGLES:                        ; 12 x (Y, X, pointer, control): the tanks
    db NSING*4 dup (0)          ; and the ground's
QUADS:                          ; the field's four quads: Y, X, then
    db 40 dup (0)               ; 4 x (pointer, control)
; The words' rows, WORDS1 and WORDS2: the quads once more, the letters of A
; at columns 0, 2, 4, 6, of B at 1, 3, 5, 7, C and D the next eight. Empty.
    include "gwords.inc"

; quad_write: the four quads from offset r1 of this page. 316 cycles.
; Clobbers A, r0-r2.
quad_write:
    mov r0,#vdc_quad0
    mov r2,#4
qw_l:
    rept 2                      ; Y, X
    mov a,r1
    movp a,@a
    movx @r0,a
    inc r0
    inc r1
    endm
QCH set 0
    rept 4
    mov a,r1
    movp a,@a
    movx @r0,a                  ; the pointer
    inc r0
    inc r1
    mov a,r1
    movp a,@a
    movx @r0,a                  ; the control byte
    inc r0
    inc r1
    if QCH<3
    inc r0                      ; (the next character's Y and X: the same)
    inc r0
    endif
QCH set QCH+1
    endm
    djnz r2,qw_l
    ret

; sing_write: r2 pairs of bytes from offset r1 of this page into the VDC's
; from r0. 16 cycles a pair. Clobbers A, r0-r2.
sing_write:
    rept 2
    mov a,r1
    movp a,@a
    movx @r0,a
    inc r0
    inc r1
    endm
    djnz r2,sing_write
    ret

; oneget: A = byte A of this page (by FCALL).
oneget:
    movp a,@a
    ret

    if $ > 600h
    error "page $5 has left the page"
    endif
