; core.inc -- the fixed half's page $7: the start, page switching, the
; mailbox's POKE, the sound's countdown.

    org 700h
; start: a console RESET does not reset the cartridge, so the page mapped and
; the fixed half survive it; the boot (page 0) puts back what it needs.
start:                          ; (a reset leaves interrupts off, the counter
    mov a,#P1_MAIN              ; stopped)
    outl p1,a
    clr a
    call sel_page               ; page 0
st_boot:
    jmp 800h                    ; its entry 0 (A = 0): the boot

; sel_page: map page A at $800-$F1F. Main program, P1 = P1_MAIN.
; Clobbers A, r0, r1.
sel_page:
    mov r1,a
    mov r0,#CURPG
    movx @r0,a
    mov r0,#FN_W_REGSEL
    mov a,#FN_REG_CODEBANK
    movx @r0,a
    inc r0
    mov a,r1
    movx @r0,a
    ret

; farcall: entry A of page r7, then the caller's page back. From a page:
;     mov r7,#PG_x / mov a,#E_y / FCALL farcall
; One level: an entry it runs may not farcall. Results come back in r2-r5 or
; external RAM (A and r0, r1, r6 are spent getting home). Clobbers r6.
farcall:
    mov r6,a
    mov r0,#CURPG
    movx a,@r0
    mov r0,#OLDPG
    movx @r0,a
    mov a,r7
    call sel_page
    mov a,r6
    call 800h                   ; the page's dispatcher (page.inc)
    sel mb0
    mov r0,#OLDPG
    movx a,@r0
    call sel_page
    ret

; poke_at: aim POKE at the fixed half's address r2:A (r2 = $4-$7). Leaves the
; register file selecting POKE, so each poke_b after it is one MOVX (and
; inline, `mov r0,#FN_W_REGDATA` once, then `movx @r0,a` a byte).
; Clobbers A, r0, r1.
poke_at:
    mov r1,a
    mov r0,#FN_W_REGSEL
    mov a,#FN_REG_POKE_LO
    movx @r0,a
    inc r0
    mov a,r1
    movx @r0,a
    dec r0
    mov a,#FN_REG_POKE_HI
    movx @r0,a
    inc r0
    mov a,r2
    add a,#0FCh                 ; - 4: offset from $400
    movx @r0,a
; poke_sel: select POKE again, the pointer where it was (a reply read or a
; page switch selects another register). Clobbers A, r0.
poke_sel:
    mov r0,#FN_W_REGSEL
    mov a,#FN_REG_POKE
    movx @r0,a
    ret

; poke_b: store A at the POKE pointer and advance it. Clobbers r0.
poke_b:
    mov r0,#FN_W_REGDATA
    movx @r0,a
    ret

; snd_vbl: the vblank's sound, A = SNDCNT (nonzero), r1 at it. A queued one
; waits for the main loop; a playing one counts down and stops at 0. VDC
; selected. Clobbers A, r0.
snd_vbl:
    jb7 sv_x
    dec a
    mov @r1,a
    jnz sv_x
    mov r0,#vdc_soundctrl
    movx @r0,a
sv_x:
    ret

; ring_get: A = the ring's byte A (by FCALL).
ring_get:
    orl a,#80h
    movp a,@a
    ret
; ring_poke: r2 bytes from the ring's place r1 on to POKE. 10 cycles each.
; Clobbers A, r0-r2.
ring_poke:
    mov r0,#FN_W_REGDATA
rp_l:
    mov a,r1
    orl a,#80h
    movp a,@a
    movx @r0,a
    inc r1
    djnz r2,rp_l
    ret
    if $ > 780h
    error "core.inc: no room before the ring"
    endif
    org 780h
RING:                           ; the stream (docs/PROTOCOL.md)
    db RINGLEN dup (0)
P7_END:

    if $ > 800h
    error "page $7 has left the page"
    endif
