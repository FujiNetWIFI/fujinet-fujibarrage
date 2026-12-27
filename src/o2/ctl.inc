; ctl.inc -- page 3: the lobby's appkeys and the socket, by farcall (K_*,
; C_*). Each transaction is waited for (fn_go: frames, the display running).
; FujiNet Golf's, for FujiBarrage's key.
;
; Key 0 is the player's name, key 0x13 the game's server
; ("tcp://host:port/?table=id"). We keep the room's id (ROOM) and the name;
; C_OPEN reads the key again and streams "N:TCP://host:port/" from its reply
; straight into the OPEN. Without the key the server is the build's
; (config.inc: defspec). The server tells us who we are and the room we are
; in (TO_KEEP), and both go into the keys, so that a RESET sits down there
; again.
;
; The text here goes out to the FujiNet: ASCII.

    charset
AK_SERVER equ BARRAGE_KEY

    PAGE_HEAD
    db e_load&0FFh              ; K_LOAD: MYNAME, ROOM from the keys: r2 what
                                ; there is: KH_NAME, KH_ROOM
    db e_open&0FFh              ; C_OPEN: the socket: r2 = 1 open, 0 not
    db e_close&0FFh             ; C_CLOSE: the socket closed
    db e_keep&0FFh              ; K_KEEP: MYNAME and ROOM as the op at OPAT
e_load:                         ; has them, and into the keys
    jmp k_load
e_open:
    jmp c_open
e_close:
    jmp c_close
e_keep:
    jmp k_keep

; k_load: MYNAME = key 0, letters and digits up to 8, upper-cased; ROOM what
; follows the "=" of key 0x13, lower-cased; both NUL padded (TXBUF, then
; the fixed half). Clobbers A, r0-r7.
k_load:
    mov r1,#TXBUF             ; (the room, then the name)
    mov r2,#ROOM_LEN+NAME_LEN
    clr a
kl_z:
    movx @r1,a
    inc r1
    djnz r2,kl_z
    mov r5,#0                   ; the name
    call ak_read
    jz kl_room
    mov r6,a                    ; bytes
    mov r3,#2                   ; reply offset
    mov r1,#TXBUF+ROOM_LEN
kl_n:
    mov a,r3
    call rx_get
    call up_alnum
    jz kl_nn
    movx @r1,a
    inc r1
    mov a,r1
    xrl a,#TXBUF+ROOM_LEN+NAME_LEN
    jz kl_room
kl_nn:
    inc r3
    djnz r6,kl_n
kl_room:
    mov r5,#AK_SERVER           ; the server: its room, if it has one
    call ak_read
    add a,#256-5
    jnc kl_put                  ; (4 bytes or fewer: none)
    call url_table
kl_put:
    mov r2,#ROOM>>8
    mov a,#ROOM&0FFh
    FCALL poke_at
    mov r1,#TXBUF
    mov r3,#ROOM_LEN+NAME_LEN
kl_c:
    movx a,@r1
    FCALL poke_b
    inc r1
    djnz r3,kl_c
    mov r2,#0
    xget TXBUF+ROOM_LEN
    jz kl_1
    inc r2
kl_1:
    xget TXBUF
    jz kl_x
    inc r2
    inc r2
kl_x:
    ret

; up_alnum: A upper-cased if a letter; 0 if not a letter or a digit.
; Clobbers r7.
up_alnum:
    mov r7,a
    add a,#256-'a'              ; 'a'..'z': up
    jnc ua_1
    add a,#256-26
    jc ua_1
    mov a,r7
    add a,#256-32
    ret
ua_1:
    mov a,r7                    ; 'A'..'Z'
    add a,#256-'A'
    jnc ua_2
    add a,#256-26
    jnc ua_ok
ua_2:
    mov a,r7                    ; '0'..'9'
    add a,#256-'0'
    jnc ua_no
    add a,#256-10
    jnc ua_ok
ua_no:
    clr a
    ret
ua_ok:
    mov a,r7
    ret

    if $ > 900h
    error "ctl.inc: page $8 has run out"
    endif

; ===========================================================================
    org 900h

; c_open: the socket: CLOSE first (a reset leaves the cart's open), then
; OPEN "N:TCP://host:port/" -- from key 0x13, else defspec. r2 = 1 open, 0
; not. Clobbers A, r0-r7.
c_open:
    call c_close
    mov r5,#AK_SERVER           ; the key again: its reply holds the URL
    call ak_read
    add a,#256-5
    jc co_key
    call co_begin
    mov a,#defspec&0FFh
    call tx_str
    jmp co_go
co_key:
    call co_begin
    call spec_key
co_go:
    clr a                       ; the spec's NUL
    call fn_tx
    mov r5,#2                   ; (about 8 s: a dial can take 5)
    call fn_go_long
    mov r2,#0
    jnz co_x
    inc r2
co_x:
    ret

co_begin:                       ; OPEN: read and write, no translation
    mov r2,#NET_DEVICEID
    mov r3,#NC_OPEN
    mov r4,#2
    call fn_begin
    mov a,#NM_RW
    call fn_par1
    clr a
    jmp fn_par1

; spec_key: "N:" + the key's URL up to its "?" (a "/" before it dropped),
; upper-cased; the port if it has none; then "/". Clobbers A, r0-r3, r5-r7.
spec_key:
    clr a                       ; pass 1: r2 = the end (reply offset)
    call rx_get
    add a,#2
    mov r6,a                    ; the key's end
    mov r2,#2
sk_e:
    mov a,r2
    xrl a,r6
    jz sk_e2
    mov a,r2
    call rx_get
    jz sk_e2
    xrl a,#'?'
    jz sk_e2
    inc r2
    jmp sk_e
sk_e2:
    mov a,r2                    ; a "/" just before it: dropped
    dec a
    call rx_get
    xrl a,#'/'
    jnz sk_p
    dec r2
sk_p:
    mov a,#'N'                  ; pass 2: "N:", the URL, colons counted
    call fn_tx
    mov a,#':'
    call fn_tx
    mov r3,#2
    mov r5,#0
sk_l:
    mov a,r3
    xrl a,r2
    jz sk_port
    mov a,r3
    call rx_get
    mov r7,a
    xrl a,#':'
    jnz sk_up
    inc r5
sk_up:
    mov a,r7                    ; a..z: upper case
    add a,#256-'a'
    jnc sk_put
    add a,#256-26
    jc sk_put
    mov a,r7
    add a,#256-32
    mov r7,a
sk_put:
    mov a,r7
    call fn_tx
    inc r3
    jmp sk_l
sk_port:
    mov a,r5                    ; "tcp://host" has one colon: the port
    add a,#256-2
    jc sk_slash
    mov a,#portstr&0FFh
    call tx_str
sk_slash:
    mov a,#'/'
    jmp fn_tx

; tx_str: the NUL-ended string at offset A of page $9 into the TX stream.
; Clobbers A, r0, r1.
tx_str:
    mov r1,a
ts_l:
    mov a,r1
    movp a,@a
    jz ts_x
    call fn_tx
    inc r1
    jmp ts_l
ts_x:
    ret

    include "config.inc"        ; defspec (build.sh)
portstr: db ":9913",0

    if $ > 0A00h
    error "ctl.inc: page $9 has run out"
    endif

; ===========================================================================
    org 0A00h

; url_table: TXBUF from the reply's key (at 2): what follows its "=",
; lower-cased letters and digits, up to 8. Clobbers A, r0-r3, r6, r7.
url_table:
    clr a                       ; the key's length (under 64)
    call rx_get
    mov r2,a
    mov r3,#2
ut_eq:                          ; to the "="
    mov a,r2
    jz ut_x
    mov a,r3
    call rx_get
    inc r3
    dec r2
    xrl a,#'='
    jnz ut_eq
    mov r1,#TXBUF
ut_c:
    mov a,r2
    jz ut_x
    mov a,r3
    call rx_get
    call up_alnum
    jz ut_x
    add a,#256-'A'              ; a letter: lower case
    jnc ut_d
    add a,#'a'
    jmp ut_s
ut_d:
    add a,#'A'
ut_s:
    movx @r1,a
    inc r1
    inc r3
    dec r2
    mov a,r1
    xrl a,#TXBUF+ROOM_LEN
    jnz ut_c
ut_x:
    ret

; ak_open: OPEN_APPKEY key r5, mode r1 (0 read, 1 write): creator 1, app 1.
; A = 0 if it worked. Clobbers A, r0, r2-r4, r6, r7.
ak_open:
    mov r3,#FC_AKOPEN
    call fuji_begin
    mov a,#1                    ; creator, LE
    call fn_tx
    clr a
    call fn_tx
    mov a,#1                    ; app
    call fn_tx
    mov a,r5                    ; key
    call fn_tx
    mov a,r1                    ; mode
    call fn_tx
    clr a                       ; reserved
    call fn_tx
    jmp fn_go

; ak_read: key r5 into the reply: its length (2 bytes), then the key. A = the
; length, at most 64; 0: none. Clobbers A, r0-r7.
ak_read:
    mov r1,#0
    call ak_open
    jnz akr_none
    mov r3,#FC_AKREAD
    call fuji_begin
    call fn_go
    jnz akr_none
    mov a,#1
    call rx_get
    jnz akr_64
    clr a
    call rx_get
    mov r6,a
    add a,#256-65
    jc akr_64
    mov a,r6
    ret
akr_64:
    mov a,#64
    ret
akr_none:
    clr a
    ret

; rx_get: A = reply byte A (the window at 0: the first 208). Clobbers
; nothing else.
rx_get:
    add a,#FN_R_DATA&0FFh
    jmp mb_get

; c_close: CLOSE the socket (a NAK is fine), the link down. Clobbers A,
; r0-r7.
c_close:
    mov r2,#NET_DEVICEID
    mov r3,#NC_CLOSE
    mov r4,#0
    call fn_begin
    call fn_go
    clr a
    xset NLINK
    ret

    if $ > 0B00h
    error "ctl.inc: page $A has run out"
    endif

; ===========================================================================
    org 0B00h
    include "mail.inc"

    if $ > 0C00h
    error "ctl.inc: page $B has run out"
    endif

; ===========================================================================
    org 0C00h
; k_keep: 16 bytes of the ring, the name and the room, into MYNAME and ROOM;
; the keys that say something else are written. Clobbers A, r0-r7.
k_keep:
    mov r2,#MYNAME>>8
    mov a,#MYNAME&0FFh
    FCALL poke_at
    mov r1,#OPAT
    mov a,@r1
    mov r1,a
    mov r2,#NAME_LEN
    FCALL ring_poke
    mov a,r1
    mov r3,a
    mov r2,#ROOM>>8
    mov a,#ROOM&0FFh
    FCALL poke_at
    mov a,r3
    mov r1,a
    mov r2,#ROOM_LEN
    FCALL ring_poke
    mov r5,#0                   ; key 0 is MYNAME
    call ak_write
    mov r2,#MYNAME&0FFh
    mov r3,#NAME_LEN
    call tx_p4
    call fn_go
; ...and the server's key: the server it has, or the build's, and ROOM. The
; server passes through KEYBUF.
k_room:
    mov r5,#AK_SERVER
    call ak_read
    mov r3,a
    mov r2,#KEYBUF>>8
    mov a,#KEYBUF&0FFh
    FCALL poke_at
    mov r5,#0                   ; how long it is
    mov a,r3
    add a,#100h-5
    jc kr_key
    mov r1,#defurl&0FFh         ; the build's
kr_d:
    mov a,r1
    movp a,@a
    jz kr_put
    FCALL poke_b
    inc r1
    inc r5
    jmp kr_d
kr_key:                         ; the key's, to its "?"
    mov r1,#2
kr_k:
    mov a,r1
    call rx_get
    jz kr_put
    xrl a,#'?'
    jz kr_put
    xrl a,#'?'
    FCALL poke_b
    inc r1
    inc r5
    djnz r3,kr_k
kr_put:
    mov a,r5
    xset TMP0
    mov r5,#AK_SERVER
    call ak_write
    xget TMP0
    mov r3,a
    mov r2,#KEYBUF&0FFh
kr_w:
    mov a,r2
    FCALL vh_get
    mov r4,a
    call fn_tx
    inc r2
    djnz r3,kr_w
    mov a,r4
    xrl a,#'/'
    jz kr_t
    mov a,#'/'
    call fn_tx
kr_t:
    mov a,#ROOM&0FFh
    FCALL p4_get
    jz kr_go
    mov r1,#tabstr&0FFh
kr_s:
    mov a,r1
    movp a,@a
    jz kr_r
    call fn_tx
    inc r1
    jmp kr_s
kr_r:
    mov r2,#ROOM&0FFh
    mov r3,#ROOM_LEN
    call tx_p4
kr_go:
    jmp fn_go
tabstr: db "?table=",0
    include "defurl.inc"        ; (build.sh)

; ak_write: key r5 is being written: its bytes next (fn_tx), then fn_go.
; Clobbers A, r0-r7.
ak_write:
    mov r1,#1
    call ak_open
    mov r3,#FC_AKWRITE
    jmp fuji_begin

; tx_p4: r3 bytes from offset r2 of page $4 into the TX stream, or up to a 0.
; Clobbers A, r0, r2, r3.
tx_p4:
    mov a,r2
    FCALL p4_get
    jz tp_x
    call fn_tx
    inc r2
    djnz r3,tx_p4
tp_x:
    ret

    if $ > 0D00h
    error "ctl.inc: page $C has run out"
    endif

    PAGE_TAIL
