; page.inc -- the two ends every page carries.
;
; PAGE_HEAD at $800: farcall's dispatcher. A = an entry number; the table
; that follows (the page's own) holds the low bytes of its entry stubs, all
; within $800-$8FF because JMPP stays in its page.
;
; PAGE_TAIL: mb_get at $F00, the read stub for the mailbox page -- MOVP reads
; the page the PC is in, and $F00-$F1F is each page's own -- and on page 0 the
; FUJI claim and the APPBANK header (fuji_mailbox.h), both under the mailbox
; at run time.

; FCALL: a call into the fixed half. AS puts SEL MB0 in front of it and
; nothing behind; RET does not restore MB, so this does (tools/checkmb.py).
FCALL   macro target
    call target
    sel mb1
    endm

; JZL, JNZL, JCL, JNCL: a conditional jump to anywhere in the 2K bank (the
; 8048's own reach only to its 256-byte page): the opposite test over a JMP.
JZL     macro t
    jnz lskip
    jmp t
lskip:
    endm
JNZL    macro t
    jz lskip
    jmp t
lskip:
    endm
JCL     macro t
    jnc lskip
    jmp t
lskip:
    endm
JNCL    macro t
    jc lskip
    jmp t
lskip:
    endm

; JB0L, JB7L: JBn to anywhere in the bank (there is no "jump if clear").
JB0L    macro t
    jb0 ltake
    jmp lskip
ltake:
    jmp t
lskip:
    endm
JB7L    macro t
    jb7 ltake
    jmp lskip
ltake:
    jmp t
lskip:
    endm

PAGE_HEAD macro {GLOBALSYMBOLS}
    org 800h
pg_disp:
    add a,#pg_tab&0FFh
    jmpp @a
pg_tab:
    endm

PAGE_TAIL macro {GLOBALSYMBOLS}
    org 0F00h
mb_get:                         ; A = offset in page $F00 -> the byte there
    movp a,@a
    ret

; far_go: enter page A at its entry r7, one way (a screen hands over to the
; next). The store to CODEBANK changes the code under the PC, so everything
; after it is the same bytes, at the same address, in every page.
far_go:
    mov r1,a
    mov r0,#CURPG
    movx @r0,a
    mov r0,#FN_W_REGSEL
    mov a,#FN_REG_CODEBANK
    movx @r0,a
    inc r0
    mov a,r1
    movx @r0,a                  ; the page changes here
    mov a,r7
    jmp 800h
    if PAGE=0
    org 0F2Ch
    db "FUJI"
    org O2_APP_HDR
    db "APPB",O2_APP_VERSION,NPAGES
    endif
    endm

; ---- external RAM (P1 = P1_MAIN): the variables in ram.inc ----
; xget: A = XRAM[r0]. xset: XRAM[r0] = A.
xget    macro adr
    mov r0,#adr
    movx a,@r0
    endm
xset    macro adr
    mov r0,#adr
    movx @r0,a
    endm
xinc    macro adr
    mov r0,#adr
    movx a,@r0
    inc a
    movx @r0,a
    endm
xorb    macro adr,bits
    mov r0,#adr
    movx a,@r0
    orl a,#bits
    movx @r0,a
    endm

; FARC: entry e of page pg, and back (one level). GOTO: one way.
FARC    macro pg,e
    mov r7,#pg
    mov a,#e
    FCALL farcall
    endm
GOTO    macro pg,e
    mov r7,#e
    mov a,#pg
    jmp far_go
    endm
