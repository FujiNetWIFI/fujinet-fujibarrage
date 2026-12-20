; net.asm -- the link (the Astrocade client's p_net.inc in z80asm, for the stock
; ColecoVision): one step a frame that never waits. The FujiNet's TCP socket is driven
; one transaction at a time, each posted in one frame and seen answered in a later one.
; The order: a WRITE of whatever is to be sent; else, with bytes known waiting (nbw),
; a READ of them, up to RD_MAX; else a STATUS. A READ never asks for more than is
; waiting (firmware before afe7dddaa drops a short read's bytes). Every answer replaces
; the reply window, so a READ's bytes are decoded (a chunk a step) before anything else
; is posted.
;
; What is to be sent is kept as intents (txf) and encoded only when a WRITE goes out:
; each frame built in rawbuf (type, payload, Fletcher-16), its COBS streamed into the
; transaction, then a 0. The server's frames are decoded as they come, straight from
; the reply window: COBS, a running Fletcher, the last two bytes held back (they are the
; sums), and applied as they come: a patch's bytes into the state, a script's into the
; script buffer (both in VRAM: vput), the CATALOG dropped (ours is in ROM). A terrain
; frame is parsed but not yet drawn (M2). A bad frame asks for what it touched again
; (RESYNC).
;
; The hold (CAP_HOLD): a segment's last frame says S_HOLD and the server sends nothing
; more until our D; the main loop plays it with no transaction out, then ndone owes the D.

; ---- VRAM bytes: the state and the script --------------------------------------
; vput: HL = VRAM address, A = byte. Keeps BC, DE, HL.
vput:   push    af
        call    vlock
        call    vd
        ld      a,l
        out     (VDPC),a
        ld      a,h
        or      $40
        out     (VDPC),a
        pop     af
        out     (VDPD),a
        call    vd
        jp      vfree
; vget: HL = VRAM address -> A = the byte. Keeps BC, DE, HL.
vget:   call    vlock
        call    vd
        ld      a,l
        out     (VDPC),a
        ld      a,h
        out     (VDPC),a
        call    vd
        in      a,(VDPD)
        call    vd
        jp      vfree

; ---- entries ---------------------------------------------------------------------
; ninit: a fresh link: the counters, the decoder, nothing out or owed.
ninit:  xor     a
        ld      (nkind),a
        ld      (nwait),a
        ld      hl,nevt
        ld      b,roomhave-nevt+1
ni1:    ld      (hl),a
        inc     hl
        djnz    ni1
        ld      a,$FF
        ld      (roomn),a
        ld      (ntv),a
        ret

; nhello: sit in the room: the counters, the state zeroed (it comes whole), HELLO due,
; no seat yet.
nhello: call    ninit
        call    vlock
        call    vd
        ld      hl,ST_V
        ld      bc,STATE_SIZE
        xor     a
        call    vfill
        call    vfree
        ld      a,(nlink)
        and     NL_LINK
        or      NL_JOINED
        ld      (nlink),a
        ld      a,TX_HELLO
        ld      (txf),a
        ld      a,NONE
        ld      (myseat),a
        ld      hl,0
        ld      (joint),hl
        ret

; ndone: the segment played (or given up): D(sid, seg, taken) owed, again every
; ASK_AGAIN frames until something comes.
ndone:  ld      a,(segsid)
        ld      (dsid),a
        ld      a,(segno)
        ld      (dseg),a
        xor     a
        ld      (segrdy),a
        ld      a,1
        ld      (dowed),a
        ld      a,(txf)
        or      TX_DONE
        ld      (txf),a
        ret

; nstep: one frame of the link: the transaction out answered, a chunk decoded, the next
; posted, the clocks; our seat at a commit; no state in JOIN_WAIT frames is EV_NOANS.
nstep:  xor     a
        ld      (nevt),a
        ld      a,(flags)               ; a test scene: nothing comes or goes
        and     FL_TEST
        jr      z,ns0
        xor     a
        ld      (txf),a
        ret
ns0:    ld      a,(nlink)
        and     NL_LINK
        jr      nz,ns1
        ld      a,EV_LOST
        ld      (nevt),a
        ret
ns1:    call    ntxn                    ; 1. the transaction out
        ld      a,(nevt)
        or      a
        ret     nz                      ; (lost)
        ld      a,(dleft)               ; 2. a chunk decoded
        or      a
        jr      z,ns2
        call    decode
        ld      a,(nevt)
        and     EV_ERROR
        ret     nz                      ; (an E frame: the caller's)
ns2:    ld      a,(segrdy)              ; 3. the next transaction (none with a segment to
        or      a                       ;  play: the server waits for its D)
        call    z,npost
        call    ntick                   ; 4. the clocks
        call    nsegw                   ; 5. a script waiting: the link flat out
        ld      a,(nevt)                ; a commit: our seat
        and     EV_STATE
        jr      z,ns3
        ld      hl,ST_V+OFF_MY_SEAT
        call    vget
        ld      (myseat),a
ns3:    ld      a,(nlink)               ; joined, nothing heard: JOIN_WAIT
        and     NL_JOINED|NL_HEARD
        cp      NL_JOINED
        ret     nz
        ld      hl,(joint)
        ld      a,(dt)
        ld      e,a
        ld      d,0
        add     hl,de
        ld      (joint),hl
        ld      de,JOIN_WAIT
        or      a
        sbc     hl,de
        ret     c
        ld      a,(nevt)
        or      EV_NOANS
        ld      (nevt),a
        ret

; nsegw: a script waits for its next segment (nothing else runs then): the transactions
; one after another, each as soon as the last is answered, until the segment is whole or
; the frame is over.
nsegw:  ld      a,(shown)
        cp      S_FIELD
        ret     nz
        ld      a,(inscr)
        or      a
        ret     z
        ld      a,(frames)
        push    af
nsw1:   ld      a,(segrdy)              ; whole, or something else came: done
        or      a
        jr      nz,nsw9
        ld      a,(nevt)
        and     EV_ERROR|EV_LOST|EV_TERR
        jr      nz,nsw9
        pop     af                      ; the frame over: done
        push    af
        ld      hl,frames
        cp      (hl)
        jr      nz,nsw9
        call    ntxn2
        ld      a,(nevt)
        and     EV_LOST
        jr      nz,nsw9
        ld      a,(dleft)
        or      a
        jr      z,nsw2
        call    decode
nsw2:   ld      a,(credited)            ; taken - credited >= 48: a credit
        ld      b,a
        ld      a,(taken)
        sub     b
        cp      48
        jr      c,nsw3
        ld      a,(txf)
        or      TX_CREDIT
        ld      (txf),a
nsw3:   ld      a,(segrdy)
        or      a
        call    z,npost
        jr      nsw1
nsw9:   pop     af
        ret

; ---- the transactions ------------------------------------------------------------
; ntxn: 1. the transaction out: answered? Its answer taken (a READ's bytes to decode, a
; STATUS's bytes waiting and its word on the socket).
ntxn:   ld      a,(nkind)
        or      a
        ret     z
        ld      hl,nwait
        inc     (hl)
        ld      a,(hl)
        cp      NTIMEOUT
        jr      z,nlost
        jr      ntx1
; ntxn2: ntxn without its frame's count (nsegw asks within a frame).
ntxn2:  ld      a,(nkind)
        or      a
        ret     z
ntx1:   call    mdone
        ret     nz                      ; still out
        ld      hl,nkind
        ld      c,(hl)
        ld      (hl),0
        call    mack
        jr      nz,nt9                  ; a NAK: nothing
        ld      a,c
        cp      NK_READ
        jr      nz,nt2
        ld      a,(FNRXLL)              ; a READ's bytes: decode them
        ld      (dleft),a
        xor     a
        ld      (drpos),a
        ret
nt2:    cp      NK_STATUS
        ret     nz
        ld      hl,(FNRDATA)            ; STATUS: the bytes waiting, to be read
        ld      (nbw),hl
        ld      a,h
        or      l
        ret     nz
        ld      a,(FNRDATA+2)           ; ... or none, but connected
        or      a
        ret     nz
        jr      nlost
nt9:    ld      hl,0                    ; (what is waiting asked again: a STATUS)
        ld      (nbw),hl
        ret
nlost:  xor     a
        ld      (nlink),a
        ld      (nkind),a               ; (given up on: sclose has nothing to wait for)
        ld      a,(nevt)
        or      EV_LOST
        ld      (nevt),a
        ret

; npost: 3. the next transaction, once nothing is out and the last READ is decoded: a
; WRITE, else a READ of what is waiting, else a STATUS.
npost:  ld      a,(nkind)
        or      a
        ret     nz
        ld      a,(dleft)
        or      a
        ret     nz
        ld      a,(txf)
        or      a
        jp      nz,postw
        ld      hl,(nbw)
        ld      a,h
        or      l
        jr      nz,postr
        ld      e,NCSTAT                ; none known waiting: STATUS
        ld      l,2
        call    mstartn
        xor     a
        call    fnparb
        xor     a
        call    fnparb
        ld      a,NK_STATUS
        jr      npgo
postr:  ld      de,RD_MAX               ; READ what is waiting, up to RD_MAX
        or      a
        sbc     hl,de
        jr      nc,npr1                 ; (RD_MAX of it, the rest kept)
        add     hl,de                   ; (all of it)
        ex      de,hl
        ld      hl,0
npr1:   ld      (nbw),hl                ; nbw: what is left
        push    de                      ; DE: the READ's length
        ld      e,NCREAD
        ld      l,1
        call    mstartn
        pop     hl
        call    mparw
        ld      a,NK_READ
npgo:   ld      (nkind),a               ; posted: kind A
        xor     a
        ld      (nwait),a
        jp      mpost

; postw: every frame txf wants, in one WRITE: its length first (each frame's raw length
; + 2: COBS adds one, then the 0), then the frames.
postw:  ld      hl,flen
        ld      a,(txf)
        ld      c,a
        ld      b,8
        xor     a
pw1:    rr      c
        jr      nc,pw2
        add     a,(hl)
pw2:    inc     hl
        djnz    pw1
        ld      c,a
        ld      a,(txf)                 ; the action's: its args'
        and     TX_ACT
        ld      a,c
        jr      z,pw2a
        ld      a,(anarg)
        add     a,1+2+2+2
        add     a,c
pw2a:   push    af
        ld      e,NCWRITE
        ld      l,1
        call    mstartn
        pop     af
        ld      l,a
        ld      h,0
        call    mparw
        xor     a                       ; each frame, in bit order
pw3:    ld      (bk),a
        call    bitof                   ; C = its bit
        ld      a,(txf)
        and     c
        jr      z,pw4
        call    build
        call    cobsout
pw4:    ld      a,(bk)
        inc     a
        cp      8
        jr      nz,pw3
        xor     a
        ld      (txf),a
        ld      a,NK_WRITE
        jr      npgo

; bitof: C = bit A (0-7). Clobbers A.
bitof:  ld      c,1
        or      a
        ret     z
bo1:    sla     c
        dec     a
        jr      nz,bo1
        ret

; the frames, by TXF bit: raw length + 2 (type, payload, 2 sums; COBS's 1; the 0), and
; the type; the action's length is its args' (postw)
flen:   defb    1+30+2+2, 0, 1+3+2+2, 1+1+2+2, 1+0+2+2, 1+8+2+2, 1+0+2+2, 1+0+2+2
ftypes: defb    SC_HELLO, SC_ACT, SC_DONE, SC_CREDIT, SC_PING, SC_RESYNC, SC_ROOMS, SC_BYE

; build: frame bk (a TXF bit's number) into rawbuf: its type, its payload, then the two
; Fletcher sums; rawn its length.
build:  ld      a,(bk)
        ld      c,a
        ld      b,0
        ld      hl,ftypes
        add     hl,bc
        ld      a,(hl)
        ld      de,rawbuf
        ld      (de),a
        inc     de
        ld      a,c
        or      a
        jr      z,bhello
        dec     a
        jr      z,bact
        dec     a
        jr      z,bdone
        dec     a
        jr      z,bcred
        dec     a
        jp      z,bsum                  ; PING
        dec     a
        jr      z,bresy
        jp      bsum                    ; the rest: no payload
bhello: ld      hl,hello0               ; version, flags
        ld      bc,2
        ldir
        ld      hl,srvtbl               ; the room's id, our name (NUL-padded)
        ld      bc,ROOM_LEN
        ldir
        ld      hl,myname
        ld      bc,NAME_LEN
        ldir
        ld      hl,hello1               ; our shape
        ld      bc,12
        ldir
        jp      bsum
bact:   ld      hl,aseq                 ; seq, act, its args
        ld      a,(anarg)
        add     a,2
        ld      c,a
        ld      b,0
        ldir
        jp      bsum
bdone:  ld      a,(dsid)                ; sid, seg, taken (credit starts again from it)
        ld      (de),a
        inc     de
        ld      a,(dseg)
        ld      (de),a
        inc     de
bcred:  ld      a,(taken)               ; what we've taken (and credited with it)
        ld      (credited),a
        ld      (de),a
        inc     de
        jp      bsum
bresy:  ld      a,(taken)               ; taken, tv, sid, seg, off16 0, cat16
        ld      (credited),a
        ld      (de),a
        inc     de
        ld      a,(ntv)
        ld      (de),a
        inc     de
        ld      a,(segsid)
        ld      (de),a
        inc     de
        ld      a,(segno)
        ld      (de),a
        inc     de
        xor     a
        ld      (de),a
        inc     de
        ld      (de),a
        inc     de
        ld      (seglen),a              ; (the segment again from its start)
        ld      (seglen+1),a
        push    de
        ld      hl,ST_V+OFF_CAT_LEN     ; all of the catalog: ours is in ROM
        call    vget
        ld      e,a
        inc     hl
        call    vget
        ld      d,a
        ld      a,d
        or      e
        jr      nz,brs1
        ld      de,CATLEN
brs1:   ld      h,d
        ld      l,e
        pop     de
        ex      de,hl
        ld      (hl),e
        inc     hl
        ld      (hl),d
        inc     hl
        ex      de,hl
bsum:   ex      de,hl                   ; Fletcher-16 over rawbuf up to DE
        ld      de,rawbuf
        or      a
        sbc     hl,de
        ld      b,l                     ; its length
        ld      a,l
        add     a,2
        ld      (rawn),a                ; and the sums
        ex      de,hl
        ld      c,0                     ; s1
        ld      d,0                     ; s2
bs1:    ld      a,c
        add     a,(hl)
        call    mod255
        ld      c,a
        add     a,d
        call    mod255
        ld      d,a
        inc     hl
        djnz    bs1
        ld      (hl),c
        inc     hl
        ld      (hl),d
        ret
hello0: defb    PROTO_VERSION, 0
hello1: defb    FIELD_W & 255, FIELD_W / 256, FIELD_H, PAR, 60, TANK_W, TANK_H
        defb    SCRIPT_BUF & 255, SCRIPT_BUF / 256, 0, CAP_HOLD | CAP_SKILL, PLAT_COLECO

; mod255: A, just added (CY its carry), mod 255: a carry is 1 (256 is 1 mod 255), and 255 is 0.
mod255: jr      nc,mod1
        inc     a
mod1:   cp      255
        ret     nz
        xor     a
        ret

; cobsout: rawbuf's rawn bytes as COBS into the TX stream, then a 0: each run up to a
; zero (or the end) is its length + 1, then its bytes.
cobsout:
        ld      hl,rawbuf               ; HL: the run's start
        ld      a,(rawn)
        ld      b,a                     ; bytes left
co1:    push    hl                      ; a run: up to a zero or the end
        ld      c,0
co2:    ld      a,b
        or      a
        jr      z,co3
        ld      a,(hl)
        or      a
        jr      z,co3
        inc     hl
        inc     c
        dec     b
        jr      co2
co3:    pop     hl
        ld      a,c                     ; its code: length + 1
        inc     a
        call    fntxbyt
        ld      a,c
        or      a
        jr      z,co5
co4:    ld      a,(hl)
        call    fntxbyt
        inc     hl
        dec     c
        jr      nz,co4
co5:    ld      a,b                     ; the end: the frame's 0
        or      a
        jr      z,co6
        inc     hl                      ; a zero: past it, the next run
        dec     b
        jr      co1
co6:    xor     a
        jp      fntxbyt

; ntick: 4. the clocks: a RESYNC owed, a credit, the keepalive, HELLO again, our D
; again, a silent link given up.
ntick:  ld      hl,rhold                ; a RESYNC owed, once the gap is over
        ld      a,(hl)
        and     $7F
        jr      z,ntk2
        dec     (hl)
        jr      ntk3
ntk2:   bit     7,(hl)
        jr      z,ntk3
        ld      (hl),RESYNC_GAP
        ld      a,(txf)
        or      TX_RESYNC
        ld      (txf),a
ntk3:   ld      a,(credited)            ; taken - credited >= 48: a credit
        ld      b,a
        ld      a,(taken)
        sub     b
        cp      48
        jr      c,ntk4
        ld      a,(txf)
        or      TX_CREDIT
        ld      (txf),a
ntk4:   ld      hl,(quiet)              ; quiet > DEAD_AFTER: gone
        inc     hl
        ld      (quiet),hl
        ld      de,DEAD_AFTER+1
        or      a
        sbc     hl,de
        jp      nc,nlost
        ld      hl,(qping)              ; every PING_EVERY: a credit and a PING
        inc     hl
        ld      (qping),hl
        ld      de,PING_EVERY
        or      a
        sbc     hl,de
        jr      nz,ntk6
        ld      (qping),hl
        ld      a,(txf)
        or      TX_CREDIT|TX_PING
        ld      (txf),a
ntk6:   ld      a,(dowed)               ; our D unanswered for ASK_AGAIN: again
        or      a
        jr      z,ntk7
        inc     a
        ld      (dowed),a
        cp      ASK_AGAIN
        jr      c,ntk7
        ld      a,1
        ld      (dowed),a
        ld      a,(txf)
        or      TX_DONE
        ld      (txf),a
ntk7:   ld      hl,qask                 ; every ASK_AGAIN: HELLO, if unanswered
        inc     (hl)
        ld      a,(hl)
        cp      ASK_AGAIN
        ret     c
        ld      (hl),0
        ld      a,(nlink)
        and     NL_JOINED|NL_HEARD
        cp      NL_JOINED
        ret     nz
        ld      a,(txf)
        or      TX_HELLO
        ld      (txf),a
        ret

; ---- the decoder -----------------------------------------------------------------------
; decode: up to DCHUNK of the READ's bytes (all while a script waits); taken counts
; them. One loop, the common path (a patch's byte) inline. HL walks the reply (F8xxh),
; B counts the chunk.
decode: ld      b,DCHUNK                ; this chunk: DCHUNK at most; all of the READ while
        ld      a,(shown)               ;  a script waits for its next segment (nothing
        cp      S_FIELD                 ;  else runs then)
        jr      nz,de0
        ld      a,(inscr)
        or      a
        jr      z,de0
        ld      b,$FF
de0:    ld      a,(dleft)
        cp      b
        jr      c,de1
        ld      a,b
de1:    ld      b,a
        ld      c,a
        ld      a,(dleft)
        sub     c
        ld      (dleft),a
        ld      a,(drpos)
        ld      (drpos0),a
        ld      l,a
        ld      h,FNRPAGE
dc1:    ld      a,(hl)
        inc     l
        or      a
        jp      z,dcend                 ; 0: a frame's end
        ld      c,a
        ld      a,(dcode)
        or      a
        jp      z,dccode
        dec     a                       ; a data byte
        ld      (dcode),a
        ld      a,c
; dem: into the two held back (D1 the older, D2); the one pushed out is the frame's,
; once two are held
dem:    ld      c,a
        ld      a,(dn)
        cp      2
        jp      c,demn
        ld      a,(d1)
        ld      e,a                     ; E: the frame's byte
        ld      a,(d2)
        ld      (d1),a
        ld      a,c
        ld      (d2),a
        ld      a,(s1)                  ; s1 += b, s2 += s1 (mod 255)
        add     a,e
        jr      nc,dp1
        inc     a
dp1:    cp      255
        jr      nz,dp2
        xor     a
dp2:    ld      (s1),a
        ld      c,a
        ld      a,(s2)
        add     a,c
        jr      nc,dp3
        inc     a
dp3:    cp      255
        jr      nz,dp4
        xor     a
dp4:    ld      (s2),a
        ld      a,(fidx)
        or      a
        jr      z,dptype
        ld      a,(ftype)
        cp      CS_PATCH
        jr      z,dpatch
        ld      a,(fidx)                ; the rest: the payload's place + 2 (to 255)
        inc     a
        jr      z,dpo
        ld      (fidx),a
dpo:    push    bc
        push    hl
        call    payload
        pop     hl
        pop     bc
        jr      dcn
dptype: ld      a,1                     ; its type
        ld      (fidx),a
        ld      a,e
        ld      (ftype),a
        xor     a
        ld      (qst),a
        ld      (gst),a
        ld      (gskip),a
        ld      (gpast),a
        jr      dcn
dpatch: ld      a,(qst)                 ; a patch
        cp      3
        jr      z,dpq
        call    qhdr
        jr      dcn
dpq:    push    hl                      ; its run's byte, into the state (VRAM)
        ld      hl,(qoff)
        push    de
        ld      de,ST_V
        add     hl,de
        pop     de
        ld      a,e
        call    vput
        ld      hl,(qoff)
        inc     hl
        ld      (qoff),hl
        pop     hl
        ld      a,(qlen)
        dec     a
        ld      (qlen),a
        jr      nz,dcn
        ld      (qst),a                 ; (the run's last: the next run's header)
dcn:    dec     b                       ; the chunk's next
        jp      nz,dc1
dcout:  ld      a,l                     ; taken += the bytes decoded
        ld      (drpos),a
        ld      hl,drpos0
        sub     (hl)
        ld      hl,taken
        add     a,(hl)
        ld      (hl),a
        ret
demn:   inc     a                       ; (not two held yet)
        ld      (dn),a
        ld      a,(d2)                  ; the delay line still steps
        ld      (d1),a
        ld      a,c
        ld      (d2),a
        jr      dcn
dccode: ld      a,c                     ; a block's code (C): its data bytes
        dec     a
        ld      (dcode),a
        ld      a,(dflag)               ; (D: the last block's)
        ld      d,a
        ld      a,c
        cp      255
        ld      a,DF_BLK
        jr      nz,dcc1
        ld      a,DF_BLK|DF_255
dcc1:   ld      (dflag),a
        ld      a,d                     ; the zero before it, unless it's the frame's
        cp      DF_BLK                  ;  first or after a 254-byte one
        jr      nz,dcn
        xor     a
        jp      dem
dcend:  push    bc                      ; a frame's end
        push    hl
        call    frend
        pop     hl
        pop     bc
        ld      a,(nevt)                ; an error: stop
        and     EV_ERROR
        jr      nz,dcout
        jr      dcn

; qhdr: a run's header: its offset (two bytes), its length (past the state: a bad run,
; ignored). A = qst, E the byte. Preserves BC, HL.
qhdr:   or      a
        jr      nz,qh1
        ld      a,e                     ; its offset's low byte
        ld      (qoff),a
        ld      a,1
        ld      (qst),a
        ret
qh1:    cp      1
        jr      nz,qh2
        ld      a,e                     ; its high byte
        ld      (qoff+1),a
        ld      a,2
        ld      (qst),a
        ret
qh2:    cp      2
        ret     nz                      ; 4: a bad run
        ld      a,e                     ; its length
        ld      (qlen),a
        or      a
        jr      z,qhz                   ; (no bytes: the next run)
        push    hl                      ; offset + length within the state?
        push    de
        ld      hl,(qoff)
        ld      d,0
        add     hl,de
        ld      de,STATE_SIZE+1
        or      a
        sbc     hl,de
        pop     de
        pop     hl
        jr      nc,qhbad
        ld      a,3
        ld      (qst),a
        ret
qhz:    xor     a
        ld      (qst),a
        ret
qhbad:  ld      a,4
        ld      (qst),a
        ret

; payload: a byte (E) of a frame's payload but a patch's: its place fidx - 2.
payload:
        ld      a,(fidx)
        sub     2
        ld      c,a                     ; C: the payload's place (to 253)
        ld      a,(ftype)
        cp      CS_TERRAIN
        jp      z,pterr
        cp      CS_SCRIPT
        jp      z,pscr
        cp      CS_ROOM
        jr      z,proom
        cp      CS_ERROR
        ret     nz                      ; (CATALOG, COMMIT, HOLD: nothing kept)
        ld      a,c                     ; E: its code
        or      a
        ret     nz
        ld      a,e
        ld      (qoff),a
        ret
; T: index, count, then the record into the room list (ST_V) at its index's place
proom:  ld      a,c
        or      a
        jr      nz,prm2
        ld      a,e                     ; the index
        cp      MAX_ROOMS
        jr      c,prm1
        ld      a,$FF
prm1:   ld      (qlen),a
        ret
prm2:   cp      1
        jr      nz,prm3
        ld      a,e                     ; the count, at most MAX_ROOMS
        cp      MAX_ROOMS+1
        jr      c,prm2a
        ld      a,MAX_ROOMS
prm2a:  ld      (qoff),a
        ret
prm3:   sub     2                       ; a record's byte: ST_V + index x 24 + place - 2
        cp      ROOM_REC
        ret     nc
        ld      c,a
        ld      a,(qlen)
        cp      $FF
        ret     z
        ld      l,a                     ; 24 index
        ld      h,0
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      d,h
        ld      a,l
        add     hl,hl
        add     a,l
        ld      l,a
        ld      a,d
        adc     a,h
        ld      h,a
        ld      b,0
        add     hl,bc
        ld      bc,ST_V
        add     hl,bc
        ld      a,e
        jp      vput

; G: base tv, new tv, flags, x16, then a column's entry each (net.c's CS_TERRAIN). M1
; parses them and draws nothing (M2's field); a base not ours (nor FF, the whole field)
; is skipped and asked again at its end.
pterr:  ld      a,c
        cp      5
        jr      nc,pte5
        or      a
        jr      nz,pte1
        xor     a                       ; a new terrain frame: no columns collected yet
        ld      (gcols),a
        ld      hl,gbuf
        ld      (gbp),hl
        ld      a,e                     ; base: FF the whole field (being built: FE), ours,
        cp      $FF                     ;  or not ours (skipped)
        jr      z,pte0
        ld      a,(ntv)
        cp      e
        jr      nz,ptex
        ld      a,(shown)               ; ours, on the field with a script under way: the
        cp      S_FIELD                 ;  server stopped waiting for our D (a skip): the
        ret     nz                      ;  shot is over for us, the whole field again
        ld      a,(inscr)
        or      a
        ret     z
        ld      a,$FF                   ; (M2: the play page's script end; R with tv FF)
        ld      (ntv),a
        ld      hl,rhold
        set     7,(hl)
        ret
ptex:   ld      a,1
        ld      (gskip),a
        ret
pte0:   ld      a,$FE                   ; (its first frame: the field coming)
        ld      (ntv),a
        ret
pte1:   cp      1
        jr      nz,pte2
        ld      a,e                     ; its new version
        ld      (gnew),a
        ret
pte2:   cp      2
        jr      nz,pte3
        ld      a,e                     ; its flags
        ld      (gflg),a
        ret
pte3:   cp      3
        jr      nz,pte4
        ld      a,e                     ; x: the low byte
        ld      (gx),a
        ret
pte4:   ld      a,e                     ; x's high byte: past the field if not 0
        or      a
        ret     z
        ld      a,1
        ld      (gpast),a
        ret
pte5:   ld      a,(gskip)               ; a column's entry
        or      a
        ret     nz
        ld      a,(gpast)               ; (past the field's last column: nothing)
        or      a
        ret     nz
        ld      a,(gst)
        or      a
        jr      nz,pte8
        call    gcheck                  ; a new entry: room in gbuf, the group's first column
        ld      a,e                     ; its first byte: dirt from row E down (or F0:
        call    gput                    ;  no dirt; F0+n: n spans follow), kept for fld_cols
        ld      a,e
        cp      $F0
        jr      nc,pte7
        jr      ptenext
pte7:   sub     $F0
        jr      z,ptenext
        ld      (gsp),a
        ld      a,1
        ld      (gst),a
        ret
pte8:   cp      1
        jr      nz,pte9
        ld      a,e                     ; a span's top
        call    gput
        ld      a,2
        ld      (gst),a
        ret
pte9:   ld      a,e                     ; its end
        call    gput
        ld      a,1
        ld      (gst),a
        ld      hl,gsp
        dec     (hl)
        ret     nz
ptenext: xor    a                       ; the entry is whole: the next column
        ld      (gst),a
        ld      hl,gcols
        inc     (hl)
        ld      hl,gx
        inc     (hl)
        jr      nz,pn1
        ld      a,1                     ; (past the field's last)
        ld      (gpast),a
pn1:    ld      a,(gx)                  ; a group's last column done: draw it (8 columns write
        and     7                       ;  together)
        ret     nz
        jp      gflush

; S: sid, seg, flags, off16, then its bytes into the script buffer (VRAM) at off (net.c's
; CS_SCRIPT): off 0 starts the segment; a frame that isn't the next of ours (a gap) is
; asked again at its end (gskip).
pscr:   ld      a,c
        cp      5
        jr      nc,psc5
        or      a
        jr      nz,psc1
        ld      a,e
        ld      (gnew),a                ; (its shot)
        ret
psc1:   cp      1
        jr      nz,psc2
        ld      a,e
        ld      (sseg),a
        ret
psc2:   cp      2
        jr      nz,psc3
        ld      a,e
        ld      (gflg),a
        ret
psc3:   cp      3
        jr      nz,psc4
        ld      a,e
        ld      (soff),a
        ret
psc4:   ld      a,e                     ; off's high byte
        ld      (soff+1),a
        ld      hl,(soff)               ; off 0: a new segment
        ld      a,h
        or      l
        jr      nz,psc4a
        ld      (seglen),hl
        ld      (segrdy),a
        ld      a,(gnew)
        ld      (segsid),a
        ld      a,(sseg)
        ld      (segno),a
psc4a:  ld      a,(gnew)                ; ours, and the next bytes of it?
        ld      hl,segsid
        cp      (hl)
        jr      nz,pscbad
        ld      a,(sseg)
        ld      hl,segno
        cp      (hl)
        jr      nz,pscbad
        ld      hl,(soff)
        ld      de,(seglen)
        or      a
        sbc     hl,de
        ret     z
pscbad: ld      a,1
        ld      (gskip),a
        ret
psc5:   ld      a,(gskip)               ; a byte of it (E)
        or      a
        ret     nz
        ld      hl,(seglen)
        ld      bc,SCRIPT_BUF
        or      a
        sbc     hl,bc
        jr      nc,pscbad
        ld      hl,(seglen)
        ld      bc,SCRIPT_V
        add     hl,bc
        ld      a,e
        call    vput
        ld      hl,(seglen)
        inc     hl
        ld      (seglen),hl
        ret

; frend: a frame's end: its sums checked (S1, S2 against the two held back), then what
; its type does; a bad one asks for what it touched again. The frame's state reset.
frend:  ld      a,(fidx)
        or      a
        jp      z,febad                 ; nothing but the sums: malformed
        ld      a,(dn)
        cp      2
        jp      nz,febad
        ld      a,(d1)
        ld      hl,s1
        cp      (hl)
        jp      nz,febad
        ld      a,(d2)
        ld      hl,s2
        cp      (hl)
        jp      nz,febad
        ld      hl,0                    ; a good frame: the link is alive, our D heard
        ld      (quiet),hl
        ld      (qping),hl
        xor     a
        ld      (qask),a
        ld      (dowed),a
        ld      a,(ftype)
        cp      CS_COMMIT
        jr      z,fecom
        cp      CS_ERROR
        jr      z,feerr
        cp      CS_TERRAIN
        jr      z,feterr
        cp      CS_SCRIPT
        jr      z,fescr
        cp      CS_ROOM
        jp      nz,fereset
        ld      a,(qoff)                ; a room: the count, its record in
        ld      (roomn),a
        ld      a,(qlen)
        cp      MAX_ROOMS
        jp      nc,fereset
        call    bitof
        ld      a,(roomhave)
        or      c
        ld      (roomhave),a
        jp      fereset
fecom:  ld      a,(nlink)               ; a commit: the state is whole
        bit     1,a                     ; NL_JOINED
        jp      z,fereset
        or      NL_HEARD
        ld      (nlink),a
        ld      a,(nevt)
        or      EV_STATE
        ld      (nevt),a
        jp      fereset
feerr:  ld      a,(qoff)
        ld      (nerr),a
        ld      a,(nevt)
        or      EV_ERROR
        ld      (nevt),a
        jp      fereset
feterr: ld      a,(gskip)               ; terrain: not ours, asked again (the whole field)
        or      a
        jr      nz,fetbad
        call    gflush                  ; the last columns of the frame (a part of a group)
        ld      a,(gflg)                ; the last of a version: it's ours
        and     G_LAST
        jr      z,fet1
        ld      a,(gnew)
        ld      (ntv),a
fet1:   ld      a,1
        ld      (nterr),a
        ld      a,(nevt)
        or      EV_TERR
        ld      (nevt),a
        jp      fereset
fescr:  ld      a,(gskip)               ; script: a gap, asked again
        or      a
        jp      nz,febad
        ld      a,(gflg)                ; its last frame: the segment is whole
        and     S_LAST_FRAME
        jp      z,fereset
        ld      a,(gflg)
        ld      (segflg),a
        ld      a,1
        ld      (segrdy),a
        ld      a,(nevt)
        or      EV_SCRIPT
        ld      (nevt),a
        jp      fereset
fetbad: ld      a,$FF                   ; the field not to be trusted
        ld      (ntv),a
febad:  ld      a,(ftype)               ; (a bad terrain frame: the whole field again)
        cp      CS_TERRAIN
        jr      nz,feb1
        ld      a,$FF
        ld      (ntv),a
feb1:   ld      hl,rhold                ; a RESYNC owed
        set     7,(hl)
        ld      hl,nbad                 ; (counted, for the rigs)
        inc     (hl)
        jp      nz,fereset
        dec     (hl)
fereset: xor    a
        ld      (dcode),a
        ld      (dflag),a
        ld      (dn),a
        ld      (fidx),a
        ld      (s1),a
        ld      (s2),a
        ld      (qst),a
        ret
