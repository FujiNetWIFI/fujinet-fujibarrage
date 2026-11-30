; main.asm -- M1's link test: the cart found, its protocol, the appkeys, the socket, HELLO,
; and the state coming back (seat, phase, bytes taken, bad frames), a far call into
; pages 0 and 1.
main:   ld      de,0*256+1
        call    txt_begin
        ld      hl,s_title
        call    tx_str
        call    txt_end
        ld      de,1*256+1
        call    txt_begin
        ld      hl,s_proto
        call    tx_str
        ld      a,(FNPVER)
        call    tx_hex
        ld      a,' '
        call    tx_put
        call    farcall
        defb    0
        defw    p0_hello
        ld      a,' '
        call    tx_put
        call    farcall
        defb    1
        defw    p1_hello
        call    txt_end
        call    akload
        ld      de,3*256+1              ; the name, the server
        call    txt_begin
        ld      hl,s_name
        call    tx_str
        ld      hl,myname
        call    tx_str
        call    txt_end
        ld      de,4*256+1
        call    txt_begin
        ld      hl,s_room
        call    tx_str
        ld      hl,srvtbl
        call    tx_str
        ld      a,(flags)
        and     FL_ROOM
        jr      nz,m1
        ld      hl,s_none
        call    tx_str
m1:     call    txt_end
        ld      de,6*256+1
        call    txt_begin
        ld      hl,s_conn
        call    tx_str
        call    txt_end
        call    sopen
        or      a
        jr      nz,m2
        ld      de,6*256+1
        call    txt_begin
        ld      hl,s_nosock
        call    tx_str
        call    txt_end
mhalt:  halt
        jr      mhalt
m2:     ld      de,6*256+1
        call    txt_begin
        ld      hl,s_sock
        call    tx_str
        call    txt_end
        ld      a,S_FIELD-1             ; (not the field: no script is waiting)
        ld      (shown),a
        call    nhello
mloop:  call    frame
        call    nstep
        call    show_link
        jr      mloop

; frame: the next frame (halt: the NMI counts it): dt, the frames since the last (1-8)
frame:  ld      hl,(lastf)
fr1:    ld      de,(frames)
        ld      a,e
        cp      l
        jr      nz,fr2
        halt
        jr      fr1
fr2:    ld      (lastf),de
        ex      de,hl                   ; frames since the last
        or      a
        sbc     hl,de
        ld      a,h
        or      a
        jr      nz,fr3
        ld      a,l
        cp      9
        jr      c,fr4
fr3:    ld      a,8
fr4:    ld      (dt),a
        ret

; show_link: the link's state on rows 8-13
show_link:
        ld      hl,ST_V+OFF_PHASE       ; (read before a text write: the VDP has one address)
        call    vget
        ld      (t2),a
        ld      de,8*256+1
        call    txt_begin
        ld      hl,s_ev
        call    tx_str
        ld      a,(nevt)
        call    tx_hex
        ld      hl,s_nl
        call    tx_str
        ld      a,(nlink)
        call    tx_hex
        ld      hl,s_bad
        call    tx_str
        ld      a,(nbad)
        call    tx_hex
        call    txt_end
        ld      de,9*256+1
        call    txt_begin
        ld      hl,s_seat
        call    tx_str
        ld      a,(myseat)
        call    tx_hex
        ld      hl,s_phase
        call    tx_str
        ld      a,(t2)
        call    tx_hex
        ld      hl,s_taken
        call    tx_str
        ld      a,(taken)
        call    tx_hex
        call    txt_end
        ld      de,10*256+1             ; the first room-record's name, and the count
        call    txt_begin
        ld      hl,s_rooms
        call    tx_str
        ld      a,(roomn)
        call    tx_hex
        call    txt_end
        ret

s_title: defb   "FUJIBARRAGE  COLECOVISION M1", 0
s_proto: defb   "PROTO ", 0
s_name: defb    "NAME: ", 0
s_room: defb    "ROOM: ", 0
s_none: defb    "-", 0
s_conn: defb    "CONNECTING...      ", 0
s_sock: defb    "SOCKET OPEN        ", 0
s_nosock: defb  "NO SOCKET          ", 0
s_ev:   defb    "EV ", 0
s_nl:   defb    " NL ", 0
s_bad:  defb    " BAD ", 0
s_seat: defb    "SEAT ", 0
s_phase: defb   " PH ", 0
s_taken: defb   " TK ", 0
s_rooms: defb   "ROOMS ", 0
