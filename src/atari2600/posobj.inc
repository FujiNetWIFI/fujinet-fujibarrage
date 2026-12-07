; posobj.inc -- POSOBJ (the classic divide by 15, one line) and POSAT (its
; per-object offset taken off first). Both banks that position objects
; include it: the field's vblank hop and the text kernel's TXTPOS user.

; POSOBJ -- one line: object X (0 = P0, 1 = P1, 2 = M0, 3 = M1, 4 = BL) to
; colour clock A. The HMOVE that finishes it is the caller's.
POSOBJ: sta     WSYNC           ; 0
        sec                     ; 2
POS1:   sbc     #15             ; 4
        bcs     POS1            ; 6/7 per 15 clocks
        eor     #7
        asl     a
        asl     a
        asl     a
        asl     a
        sta     HMP0,x
        sta     RESP0,x
        rts
        IF      (POS1>>8) <> ((POS1+3)>>8)
        ERROR   "POSOBJ's loop crosses a page: a cycle more an iteration"
        ENDIF

; POSAT -- object X to colour clock A. POSOBJ lands an object right of its
; argument by an amount that depends on the object (measured in MAME and
; Stella alike, tools/a26/calobj.py: P0 3, the double-width P1 12, the
; missiles 2): take it off first, wrapping.
POSAT:  sec
        sbc     POSOFF,x
        bcs     PA1
        adc     #160
PA1:    jmp     POSOBJ
POSOFF: db      3,12,2,2,2
