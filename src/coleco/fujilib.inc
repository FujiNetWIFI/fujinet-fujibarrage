; fujilib.inc -- the client half of the FujiNet ColecoVision cartridge's mailbox
; (fujinet-fujiblast's, in z80asm). Both directions ride reads: a register write
; is a read of FNREGSEL+reg, then FNREGDAT+value; a reply is ROM the cart
; repaints. The NMI never reads F800h and up, so it can land mid-transaction.
; Fixed code (8000h-BFFFh): any page may call these.

; FNREGWR: register C = A. Clobbers A, B, D, E.
fnregwr:
        ld      b,a
        ld      d,FNRSELP
        ld      e,c
        ld      a,(de)                  ; arm the register
        ld      d,FNRDATP
        ld      e,b
        ld      a,(de)                  ; deliver the value
        ret

; FNTXBYT: A onto the TX stream. Clobbers A, D, E.
fntxbyt:
        ld      d,FNDATAP
        ld      e,a
        ld      a,(de)
        ret

; FNPARB: a 1-byte parameter A. Clobbers A, B, D, E.
fnparb: ld      b,a
        ld      a,1
        call    fntxbyt
        ld      a,b
        jp      fntxbyt

; FNTXSTR: the string at HL (to its NUL, not sent). Clobbers A, D, E, HL.
fntxstr:
        ld      a,(hl)
        or      a
        ret     z
        call    fntxbyt
        inc     hl
        jr      fntxstr

; FNBEGIN: a transaction: A = device, E = command, L = parameters. Rewinds the TX
; stream. Clobbers A, B, C, D, E, H, L.
fnbegin:
        push    hl
        push    de
        push    af
        ld      c,FRDATRS
        xor     a
        call    fnregwr
        pop     af
        ld      c,FRDEVIC
        call    fnregwr
        pop     de
        ld      a,e
        ld      c,FRCMD
        call    fnregwr
        pop     hl
        ld      a,l
        ld      c,FRNPARM
        jp      fnregwr

; mstartn / mstartf: a transaction on N: / the Fuji device: command E, L parameters.
mstartn:
        ld      a,NETDEV
        jp      fnbegin
mstartf:
        ld      a,FNDFUJI
        jp      fnbegin

; mparw: a 2-byte parameter, HL (low first). Clobbers A, DE.
mparw:  ld      a,2
        call    fntxbyt
        ld      a,l
        call    fntxbyt
        ld      a,h
        jp      fntxbyt

; mpost: SEQ = ACKSEQ + 1 (255 wraps to 1): the transaction goes. The SEQ is
; derived from the cart's ACKSEQ, never a counter of ours: a console RESET
; restarts us but not the cart. Clobbers A, BC, DE.
mpost:  ld      a,(FNACKSQ)
        inc     a
        jr      nz,mpo1
        inc     a
mpo1:   ld      (nseq),a
        ld      c,FRSEQ
        jp      fnregwr

; mdone: Z when the posted transaction has answered. Clobbers A.
mdone:  ld      a,(nseq)
        push    hl
        ld      hl,FNACKSQ
        cp      (hl)
        pop     hl
        ret

; mack: Z when it worked and was ACKed. Clobbers A.
mack:   ld      a,(FNERR)
        or      a
        ret     nz
        ld      a,(FNREPLY)
        cp      FCACK
        ret

; mgo: post, then wait for the answer a frame at a time, about 21 s at most (an
; OPEN may dial for seconds; the same SEQ is polled all along). Z when ACKed.
; Clobbers A, BC, DE, HL.
mgo:    call    mpost
        ld      bc,1280
mgo1:   call    mdone
        jp      z,mack
        push    bc
        call    wait1
        pop     bc
        dec     bc
        ld      a,b
        or      c
        jr      nz,mgo1
        inc     a                       ; never came: NZ
        ret

; wait1: the next frame. Clobbers A, HL.
wait1:  ld      hl,frames
        ld      a,(hl)
w1a:    halt
        cp      (hl)
        jr      z,w1a
        ret

; ---- the appkeys ----------------------------------------------------------------
; akopen: open key B (C = 0 read, 1 write): creator 1, app 1. Z when it opened.
; OPEN_APPKEY's payload is six raw bytes: creator lo, hi, app, key, mode, 0.
akopen: push    bc
        ld      e,FCOKEY
        ld      l,0
        call    mstartf
        pop     bc
        ld      a,1
        call    fntxbyt
        xor     a
        call    fntxbyt
        ld      a,1
        call    fntxbyt
        ld      a,b
        call    fntxbyt
        ld      a,c
        call    fntxbyt
        xor     a
        call    fntxbyt
        jp      mgo
; akclose: the key closed.
akclose:
        ld      e,FCCKEY
        ld      l,0
        call    mstartf
        jp      mgo
; akread: open key B and read it: the reply's first two bytes are its length (LE),
; the data follows and stays in the window until the next transaction (the caller
; closes the key after). A = the length (0, Z: none or it failed: closed).
akread: ld      c,0
        call    akopen
        jr      nz,akr8
        ld      e,FCRKEY
        ld      l,0
        call    mstartf
        call    mgo
        jr      nz,akr8
        ld      a,(FNRDATA+1)           ; its length's high byte: 0, or it isn't a key
        or      a
        jr      nz,akr8
        ld      a,(FNRDATA)
        cp      65
        jr      c,akr9
        ld      a,64
akr9:   or      a
        ret     nz
akr8:   call    akclose                 ; (a key of no bytes: closed too)
        xor     a
        ret
