; ui.asm -- the frame, the screens before a game: the title, the name wheel, the room list,
; the waiting room (the Astrocade client's p_menu.inc and p_room.inc on the text screen).
; Fixed code. A screen reads VRAM values (vget) into RAM before it writes text: the VDP has
; one address.

; frame: the next frame (halt: the NMI counts it): dt, the frames since the last (1-8), the
; controls. Clobbers A, BC, DE, HL.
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
        jp      inpoll

; msg: HL = a string, centred on a cleared screen for about 2 s
msg:    push    hl
        call    txt_clear
        ld      a,ST_LABEL
        call    tx_style
        pop     hl
        ld      d,11
        call    txt_ctr
        ld      b,120
msg1:   push    bc
        call    frame
        pop     bc
        djnz    msg1
        ret


; actq: an action to send: B its kind (ACT_*), C its argument count (the arguments in aargs); the
; next seq (never 0). One waits at a time: a second replaces it. Clobbers A.
actq:   ld      a,b
        ld      (ak),a
        ld      a,c
        ld      (anarg),a
        ld      a,(aseq)
        inc     a
        jr      nz,aq1
        inc     a
aq1:    ld      (aseq),a
        ld      a,(txf)
        or      TX_ACT
        ld      (txf),a
        ret


; ---- the text screens live in image page 1 (C000h): main.asm farcalls their entries ----------------
        SECTION code_p1
        org     $C000
; ---- the title ---------------------------------------------------------------------------
title:  ld      hl,_t_title1            ; the menus' tune
        ld      de,_t_title2
        call    sndtune
        call    txt_clear
        ld      a,ST_LABEL
        call    tx_style
        ld      d,5
        ld      hl,s_ttl
        call    txt_ctr
        ld      a,ST_NORM
        call    tx_style
        ld      d,7
        ld      hl,s_tag1
        call    txt_ctr
        ld      d,8
        ld      hl,s_tag2
        call    txt_ctr
tl1:    call    frame
        ld      a,(frames)              ; PRESS FIRE: a second on, half off
        and     $3F
        cp      40
        ld      hl,s_pfire
        jr      c,tl2
        ld      hl,s_blank
tl2:    ld      a,ST_LABEL
        call    tx_style
        ld      d,12
        call    txt_ctr
        ld      a,(evbtn)               ; FIRE or #
        or      a
        ret     nz
        ld      a,(evkey)
        cp      K_ENT
        jr      nz,tl1
        ret

; ---- the name (menus.c name_entry; no keyboard) -----------------------------------------------
; Up and down turn the letter at the cursor through A-Z and 0-9 (held, it runs on); FIRE or
; right takes it, left or * rubs out, # ends (two at least). A = 1 when it is done.
namein: call    txt_clear
        ld      a,ST_LABEL
        call    tx_style
        ld      d,2
        ld      hl,s_yname
        call    txt_ctr
        ld      a,ST_NORM
        call    tx_style
        ld      d,10
        ld      hl,s_nh1
        call    txt_ctr
        ld      d,11
        ld      hl,s_nh2
        call    txt_ctr
        ld      d,12
        ld      hl,s_nh3
        call    txt_ctr
        ld      d,13
        ld      hl,s_nh4
        call    txt_ctr
        xor     a
        ld      (t0),a                  ; t0: letters so far
        ld      (t1),a                  ; t1: the letter at the cursor (0-35)
        ld      (t3),a                  ; t3: the repeat count
        ld      hl,myname
        ld      b,NAME_LEN+1
nm0:    ld      (hl),a
        inc     hl
        djnz    nm0
nm1:    call    frame
        ld      hl,t3
        ld      a,(hl)
        or      a
        jr      z,nm2
        dec     (hl)
nm2:    ld      a,(evkey)               ; ends
        cp      K_ENT
        jp      z,nmend
        cp      K_CLR                   ; rubs out
        jr      z,nmrub
        ld      a,(t3)
        or      a
        jr      nz,nm3
        ld      a,(indir)
        bit     2,a                     ; D_LEFT
        jr      nz,nmrub
nm3:    ld      a,(evbtn)               ; takes it
        or      a
        jr      nz,nmtake
        ld      a,(t3)
        or      a
        jr      nz,nmshow
        ld      a,(indir)
        bit     3,a                     ; D_RIGHT
        jr      nz,nmtake
        bit     0,a                     ; D_UP
        jr      nz,nmup
        bit     1,a                     ; D_DOWN
        jr      nz,nmdn
        jr      nmshow
nmrub:  ld      a,(t0)
        or      a
        jr      z,nmshow
        dec     a
        ld      (t0),a
        ld      e,a
        ld      d,0
        ld      hl,myname
        add     hl,de
        ld      (hl),0
        ld      a,12
        ld      (t3),a
        jr      nmshow
nmtake: ld      a,(t0)
        cp      NAME_LEN
        jr      z,nmshow
        ld      e,a
        ld      d,0
        ld      hl,myname
        add     hl,de
        push    hl
        ld      a,(t1)
        ld      e,a
        ld      hl,pickset
        add     hl,de
        ld      a,(hl)
        pop     hl
        ld      (hl),a
        ld      hl,t0
        inc     (hl)
        ld      a,12
        ld      (t3),a
        jr      nmshow
nmup:   ld      a,(t1)
        sub     1
        jr      nc,nmud
        ld      a,35
        jr      nmud
nmdn:   ld      a,(t1)
        inc     a
        cp      36
        jr      nz,nmud
        xor     a
nmud:   ld      (t1),a
        ld      a,8
        ld      (t3),a
nmshow: ld      a,ST_NORM               ; the name, then the letter blinking
        call    tx_style
        ld      d,5
        ld      e,12
        ld      b,NAME_LEN
        ld      hl,myname
        call    txt_atn
        ld      a,(t0)
        cp      NAME_LEN
        jp      z,nm1
        ld      a,(frames)              ; the cursor: the letter, or a dash
        and     $10
        ld      a,'-'
        jr      z,nm4
        ld      a,(t1)
        ld      e,a
        ld      d,0
        ld      hl,pickset
        add     hl,de
        ld      a,(hl)
nm4:    ld      (sbuf),a
        xor     a
        ld      (sbuf+1),a
        ld      a,(t0)
        add     a,12
        ld      e,a
        ld      d,5
        ld      a,ST_HI
        call    tx_style
        ld      hl,sbuf
        call    txt_at
        jp      nm1
nmend:  ld      a,(t0)                  ; two letters at least
        cp      2
        jp      c,nm1
        ld      a,1
        ret

; ---- the rooms (menus.c table_list, net.c net_tables) -------------------------------------------
; roomlist: T asked for (again every 60 frames until the count comes); the list drawn once
; every record is in (600 frames at most); then up and down choose, FIRE or # joins: srvtbl =
; its id. A = 1 picked, 0 no list (or the link lost).
roomlist:
        ld      a,$FF
        ld      (roomn),a
        xor     a
        ld      (roomhave),a
        ld      (sel),a
        ld      (nsel),a                ; (0: the list not drawn yet)
        ld      hl,0                    ; (the frames waited)
        ld      (joint),hl
        ld      a,(txf)
        or      TX_ROOMS
        ld      (txf),a
        call    txt_clear
        ld      a,ST_NORM
        call    tx_style
        ld      d,11
        ld      hl,s_asking
        call    txt_ctr
rl1:    call    frame
        call    nstep
        ld      a,(nevt)
        and     EV_LOST
        jr      nz,rlfail
        call    tltick
        or      a
        jr      z,rl1
        cp      1
        ret     z                       ; picked
rlfail: xor     a
        ret

tltick: ld      a,(nsel)
        or      a
        jp      nz,tlui
        ld      hl,(joint)              ; waiting: 600 frames, T every 60
        inc     hl
        ld      (joint),hl
        ld      de,600
        or      a
        sbc     hl,de
        jr      c,tl1a
tlfail: ld      a,2
        ret
tl1a:   ld      a,(roomn)
        cp      $FF
        jr      nz,tl3
        ld      hl,(joint)              ; (every 60)
        ld      de,60
tl2a:   or      a
        sbc     hl,de
        jr      z,tl2b
        jr      nc,tl2a
        jp      tlon
tl2b:   ld      a,(txf)
        or      TX_ROOMS
        ld      (txf),a
tlon:   xor     a
        ret
tl3:    or      a                       ; the count: none is no answer
        jr      z,tlfail
        ld      c,a                     ; every record in?
        ld      b,0
        ld      hl,tmask-1
        add     hl,bc
        ld      a,(roomhave)
        and     (hl)
        cp      (hl)
        jp      nz,tlon
        ld      a,c
        ld      (nsel),a                ; the list
        call    txt_clear
        ld      a,ST_LABEL
        call    tx_style
        ld      d,0
        ld      hl,s_pick
        call    txt_ctr
        ld      d,12
        ld      hl,s_fjoin
        call    txt_ctr
        ld      c,0
tl4:    push    bc                      ; a room a row from row 2
        call    getroom                 ; its record -> rbuf
        pop     bc
        push    bc
        ld      a,c
        add     a,2
        ld      d,a
        ld      e,2
        ld      a,(rbuf+22)             ; its ink: waiting, or playing
        or      a
        ld      a,ST_NORM
        jr      z,tl5
        ld      a,ST_LABEL
tl5:    call    tx_style
        call    txt_begin
        ld      hl,rbuf+8               ; its name (12 bytes), seated / seats, playing: its round
        ld      b,12
        call    tx_n
        ld      a,' '
        call    tx_put
        ld      a,' '
        call    tx_put
        ld      a,(rbuf+20)
        call    tx_num
        ld      a,'/'
        call    tx_put
        ld      a,(rbuf+21)
        call    tx_num
        ld      a,(rbuf+22)
        or      a
        jr      z,tl5b
        ld      a,' '
        call    tx_put
        ld      a,'R'
        call    tx_put
        ld      a,(rbuf+23)
        call    tx_num
tl5b:   call    txt_end
        pop     bc
        inc     c
        ld      a,(nsel)
        cp      c
        jr      nz,tl4
        jp      tlon

; getroom: C = a room's index: its record (24 bytes) copied out of VRAM into rbuf
getroom:
        ld      a,c
        add     a,a
        add     a,a
        add     a,a
        ld      e,a
        add     a,a
        add     a,e
        ld      l,a
        ld      h,0
        ld      de,ST_V
        add     hl,de
        ld      de,rbuf
        ld      b,24
gr1:    call    vget
        ld      (de),a
        inc     de
        inc     hl
        djnz    gr1
        ret

tlui:   ld      a,(prvdir)              ; up, down (pushed, not held)
        cpl
        ld      b,a
        ld      a,(indir)
        and     b
        ld      (t0),a
        bit     0,a                     ; D_UP
        jr      z,tlu1
        ld      a,(sel)
        or      a
        jr      z,tlu1
        dec     a
        ld      (sel),a
tlu1:   ld      a,(t0)
        bit     1,a                     ; D_DOWN
        jr      z,tlu2
        ld      a,(sel)
        inc     a
        ld      hl,nsel
        cp      (hl)
        jr      z,tlu2
        ld      (sel),a
tlu2:   ld      a,ST_LABEL              ; the cursor
        call    tx_style
        ld      c,0
tlu3:   ld      a,c
        add     a,2
        ld      d,a
        ld      e,0
        ld      a,(sel)
        cp      c
        ld      a,' '
        jr      nz,tlu4
        ld      a,'>'
tlu4:   ld      (sbuf),a
        xor     a
        ld      (sbuf+1),a
        push    bc
        ld      hl,sbuf
        call    txt_at
        pop     bc
        inc     c
        ld      a,(nsel)
        cp      c
        jr      nz,tlu3
        ld      a,(evbtn)               ; FIRE or #: that one
        or      a
        jr      nz,tlu5
        ld      a,(evkey)
        cp      K_ENT
        jp      nz,tlon
tlu5:   ld      a,(sel)                 ; srvtbl = its id
        ld      c,a
        call    getroom
        ld      hl,rbuf
        ld      de,srvtbl
        ld      bc,ROOM_LEN
        ldir
        xor     a
        ld      (srvtbl+ROOM_LEN),a
        ld      a,1
        ret

; ---- the waiting room (room.c) ----------------------------------------------------------------
; wroom: the waiting room until the game starts. A = 0 left, 1 the link lost, 2 a game started.
wroom:  call    txt_clear
        ld      a,ST_LABEL
        call    tx_style
        ld      d,0
        ld      e,1
        ld      hl,s_wroom
        call    txt_at
        ld      a,ST_NORM
        call    tx_style
        ld      d,0
        ld      e,16
        ld      hl,srvtbl
        call    txt_at
        ld      d,12
        ld      hl,s_joining
        call    txt_ctr
        ld      a,(nlink)               ; (back from the settings: the seats again)
        and     NL_HEARD
        call    nz,wseats
wr1:    call    frame
        call    nstep
        ld      a,(nevt)
        and     EV_LOST|EV_NOANS|EV_ERROR
        jr      z,wr2
        ld      a,(nevt)                ; the server said no (3), no answer (4), the link lost (1)
        and     EV_ERROR
        jr      nz,wrerr
        ld      a,(nevt)
        and     EV_NOANS
        ld      a,1
        ret     z
        ld      a,4
        ret
wrerr:  ld      a,3
        ret
wr2:    ld      a,(nevt)
        and     EV_STATE
        jr      z,wr2b
        call    ccheck                  ; a server whose catalog isn't ours: out (5)
        jr      nz,wr2a
        ld      a,5
        ret
wr2a:   call    wseats
wr2b:
        ld      a,(evkey)               ; 1: the settings
        cp      1
        jr      nz,wr2c
        call    farcall
        defb    2
        defw    wset
        or      a
        jp      z,wroom                 ; back: the room again
        ret                             ; 1 the link lost, 2 a game began
wr2c:   ld      a,(evkey)               ; * leaves
        cp      K_CLR
        jr      z,wrleave
        ld      a,(evbtn)               ; FIRE: the host starts
        or      a
        jr      z,wr3
        call    ishost
        jr      nz,wr3
        ld      b,ACT_START
        ld      c,0
        call    actq
wr3:    ld      a,(nlink)               ; a state in, and no longer the waiting room?
        and     NL_HEARD
        jr      z,wr1
        ld      hl,ST_V+OFF_PHASE
        call    vget
        cp      PH_WAIT
        jr      z,wr1
        ld      a,2
        ret
wrleave: ld     a,(txf)                 ; BYE, a few frames to send it, the socket closed
        or      TX_BYE
        ld      (txf),a
        ld      b,20
wl1:    push    bc
        call    frame
        call    nstep
        pop     bc
        djnz    wl1
        call    sclose
        xor     a
        ret

; ccheck: Z when the state's catalog (OFF_CAT_LEN, OFF_CAT_SUM) is not ours (a server whose names and
; prices aren't these: UPDATE), NZ when it is.
ccheck: ld      hl,ST_V+OFF_CAT_LEN
        call    vget
        ld      e,a
        inc     hl
        call    vget
        ld      d,a
        ld      hl,CATLEN
        or      a
        sbc     hl,de
        jr      nz,cck9
        ld      hl,ST_V+OFF_CAT_SUM
        call    vget
        cp      CATS1
        jr      nz,cck9
        inc     hl
        call    vget
        cp      CATS2
        jr      nz,cck9
        or      1
        ret
cck9:   xor     a
        ret

; ishost: Z if we are the host.
ishost: ld      hl,ST_V+OFF_HOST
        call    vget
        ld      hl,myseat
        cp      (hl)
        ret

; wseats: the seats' rows (1-10) and the hint
wseats: ld      hl,ST_V+OFF_HOST        ; (the host's seat -> t1)
        call    vget
        ld      (t1),a
        xor     a
        ld      (t0),a                  ; t0: the seat
ws1:    ld      a,(t0)                  ; its record: 25 bytes at ST_V + OFF_SEATS + 25 t0
        ld      e,a
        add     a,a
        add     a,a
        add     a,a
        ld      d,a                     ; 8 t0
        add     a,a                     ; 16 t0
        add     a,d                     ; 24 t0
        add     a,e                     ; 25 t0
        ld      l,a
        ld      h,0
        ld      de,ST_V+OFF_SEATS
        add     hl,de
        ld      de,sbuf
        ld      b,SEAT_SIZE
ws2:    call    vget
        ld      (de),a
        inc     de
        inc     hl
        djnz    ws2
        ld      a,(t0)                  ; its row: 1 + seat
        inc     a
        ld      d,a
        ld      e,0
        ld      a,(sbuf+P_KIND)
        or      a
        jr      nz,ws3
        ld      a,ST_NORM               ; an open seat
        call    tx_style
        ld      hl,s_open
        ld      b,32
        call    txt_atn
        jr      ws6
ws3:    ld      a,ST_NORM
        call    tx_style
        call    txt_begin
        ld      a,(t0)                  ; ours: a marker
        ld      hl,myseat
        cp      (hl)
        ld      a,' '
        jr      nz,ws3a
        ld      a,'>'
ws3a:   call    tx_put
        ld      hl,sbuf                 ; its name, a bot's or a person's note, the host's
        ld      b,9
        call    tx_n
        ld      a,(sbuf+P_KIND)
        cp      KIND_BOT
        ld      hl,s_bot
        jr      z,ws4
        ld      a,(sbuf+P_FLAGS)
        and     PF_CONN
        ld      hl,s_blank6
        jr      nz,ws4
        ld      hl,s_linkd
ws4:    ld      b,10
        call    tx_n
        ld      a,(t0)                  ; the host
        ld      hl,t1
        cp      (hl)
        ld      hl,s_host
        jr      z,ws5
        ld      hl,s_blank6
ws5:    ld      b,6
        call    tx_n
        call    txt_end
ws6:    ld      hl,t0
        inc     (hl)
        ld      a,(hl)
        cp      SEATS
        jp      nz,ws1
        call    ishost                  ; the hint
        ld      hl,s_wait
        jr      nz,ws7
        ld      hl,s_hseat
ws7:    ld      a,ST_LABEL
        call    tx_style
        ld      e,1
        ld      d,12
        ld      b,31
        jp      txt_atn

s_ttl:  defb    "FUJIBARRAGE", 0
s_tag1: defb    "ARTILLERY FOR FUJINET", 0
s_tag2: defb    "2 TO 10 TANKS", 0
s_pfire: defb   "PRESS FIRE", 0
s_blank: defb   "          ", 0
s_yname: defb   "YOUR NAME", 0
s_nh1:  defb    "UP/DOWN: LETTER", 0
s_nh2:  defb    "FIRE: TAKE IT", 0
s_nh3:  defb    "LEFT: RUB OUT", 0
s_nh4:  defb    "#: DONE", 0
pickset: defb   "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
s_asking: defb  "ASKING THE SERVER...", 0
s_pick: defb    "PICK A ROOM", 0
s_fjoin: defb   "FIRE: JOIN", 0
tmask:  defb    1, 3, 7, $0F, $1F, $3F, $7F, $FF
s_wroom: defb   "WAITING ROOM:", 0
s_joining: defb "JOINING...", 0
s_open: defb    " - OPEN -", 0
s_bot:  defb    " BOT", 0
s_linkd: defb   " LINK DOWN", 0
s_host: defb    " HOST", 0
s_blank6: defb  0
s_wait: defb    "WAITING FOR THE HOST", 0
s_hseat: defb   "FIRE STARTS (BOTS FILL)", 0

        SECTION code_user
