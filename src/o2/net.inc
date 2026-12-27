; net.inc -- page 1: the link, by farcall (N_*): one step a frame that never
; waits (docs/PROTOCOL.md, "The Odyssey 2's stream").
;
; The FujiNet's TCP socket is driven one transaction at a time, each posted
; in one frame and seen answered in a later one: a WRITE of a frame that is
; due, else a STATUS now and then (is the socket still up), else a READ (with
; nothing waiting its answer is a NAK). Every answer replaces the cart's
; reply buffer, so a READ's bytes are decoded, some a frame, before anything
; else is posted.
;
; What comes is nearly all the stream: its bytes go straight into the ring,
; past what is there, and count only once the frame's sums are right.

PING_EVERY equ 150              ; pairs of frames between pings
DEAD_AFTER equ 900              ; frames without a frame: the link is gone
HELLO_AGAIN equ 60
ACT_AGAIN  equ 60
TELL_EVERY equ 8                ; frames between reports, at least
GAP_EVERY  equ 20               ; ...of a gap
NSTAT_EVERY equ 30              ; frames between STATUS checks
NTIMEOUT   equ 240              ; frames a transaction may be out
RD_MAX     equ 192              ; the most a READ asks for (the window: 208)
DCHUNK     equ 20               ; bytes decoded a frame

    PAGE_HEAD
    db e_step&0FFh              ; N_STEP
    db e_init&0FFh              ; N_INIT: the socket has just opened
e_step:
    jmp n_step
e_init:                         ; everything from NEVT to the shells: 0
    mov r0,#NEVT
    mov r2,#PTRK+2*TRKLEN-NEVT
    clr a
ni_l:
    movx @r0,a
    inc r0
    djnz r2,ni_l
    mov r0,#DLEFT
    mov r2,#EPOCH-DLEFT
ni_d:
    mov @r0,a
    inc r0
    djnz r2,ni_d
    mov r1,#FRAMES              ; the stream's epoch: not the last one's
    mov a,@r1
    mov r1,#EPOCH
    xrl a,@r1
    jnz ni_e
    inc a
ni_e:
    xrl a,@r1
    mov @r1,a
    mov r1,#FRAMES
    mov a,@r1
    xset PSEEN
    mov a,#1
    xset NHELLO
    mov a,#NL_UP
    xset NLINK
    ret

n_step:
    xget NLINK
    jz ns_lost
    call ns_txn                 ; the transaction out
    xget NEVT
    jnz ns_x
    mov r1,#DLEFT               ; its bytes
    mov a,@r1
    jz ns_none
    call decode
ns_none:
    jmp ns_clock                ; the clocks, then the next one
ns_x:
    ret
ns_lost:
    clr a
    xset NLINK
    inc a
    xset NEVT
    ret

; ns_clock: what falls due. Clobbers A, r0-r2.
ns_clock:
    xget NSTAT
    jz nc_h
    dec a
    movx @r0,a
nc_h:
    xget NHELLO                 ; HELLO, until a frame comes
    jz nc_a
    dec a
    jz nc_a
    movx @r0,a
nc_a:
    xget ASTAT                  ; an action sent, and not answered
    xrl a,#2
    jnz nc_t
    xinc AAGE
    xrl a,#ACT_AGAIN
    jnz nc_t
    mov a,#1
    xset ASTAT
nc_t:
    xget NTOLD
    inc a
    jz nc_q
    movx @r0,a
nc_q:
    xinc QUIETL
    jnz nc_q2
    xinc QUIETH
nc_q2:
    xget QUIETL
    add a,#(10000h-DEAD_AFTER)&0FFh
    xget QUIETH
    addc a,#(10000h-DEAD_AFTER)>>8
    jc ns_lost
    xget QUIETL                 ; (every other frame)
    jb0 nc_x
    xinc QPING
    xrl a,#PING_EVERY
    jnz nc_x
    movx @r0,a
    xorb NGAP,FL_PING
nc_x:
    jmp ns_post
    if $ > 900h
    error "net.inc: page $8"
    endif

; ===========================================================================
    org 0900h
; ns_txn: the transaction out: answered? Its answer taken. Clobbers A, r0-r7.
ns_txn:
    xget NKIND
    jz nt_x
    xinc NWAIT
    xrl a,#NTIMEOUT
    jnz nt_chk
    jmp ns_lost
nt_chk:
    call fn_done
    jnz nt_x                    ; still out
    xget NKIND
    mov r7,a
    clr a
    movx @r0,a
    call fn_ack
    jnz nt_x                    ; a NAK: nothing (a READ with none waiting)
    mov a,r7
    xrl a,#NK_READ
    jnz nt_nrd
    mov a,#FN_R_RXLEN_LO&0FFh
    call mb_get
    mov r1,#DLEFT
    mov @r1,a
    inc r1                      ; (DPOS)
    mov @r1,#0
    ret
nt_nrd:
    mov a,r7
    xrl a,#NK_STATUS
    jnz nt_x
    mov a,#(FN_R_DATA+2)&0FFh   ; STATUS: connected?
    call mb_get
    jnz nt_x
    mov a,#FN_R_DATA&0FFh       ; ... or bytes still waiting
    call mb_get
    jnz nt_x
    mov a,#(FN_R_DATA+1)&0FFh
    call mb_get
    jnz nt_x
    jmp ns_lost
nt_x:
    ret

; ns_post: the next transaction, once nothing is out and the last READ is
; decoded. Clobbers A, r0-r7.
ns_post:
    xget NKIND
    jnz np_x
    mov r1,#DLEFT
    mov a,@r1
    jnz np_x
    xget NHELLO                 ; HELLO due?
    dec a
    jz np_hello
    xget ASTAT                  ; an action?
    dec a
    jz np_act
    call tell_due
    jz np_nw
    jmp tell
np_hello:
    mov a,#HELLO_AGAIN
    movx @r0,a
    jmp hello
np_act:
    mov a,#2
    movx @r0,a
    clr a
    xset AAGE
    jmp action
np_nw:
    xget PEND                   ; (the main loop wants the mailbox)
    xrl a,#TO_KEEP
    jz np_x
    xget NSTAT
    jnz np_rd
    mov a,#NSTAT_EVERY
    movx @r0,a
    mov r3,#NC_STATUS           ; STATUS: two parameters, 0
    mov r4,#2
    call net_begin
    clr a
    call fn_par1
    clr a
    call fn_par1
    mov r7,#NK_STATUS
    jmp post_go
np_rd:
    mov r3,#NC_READ
    mov r4,#2
    call net_begin
    mov r6,#RD_MAX
    mov r5,#0
    call fn_par2                ; the length, then a 0
    clr a
    call fn_par1
    mov r7,#NK_READ
post_go:                        ; post it: r7 its kind
    call fn_post
    mov a,r7
    xset NKIND
    clr a
    xset NWAIT
np_x:
    ret

; net_begin: the network device's command r3, r4 parameters. Clobbers A, r0,
; r2, r6, r7.
net_begin:
    mov r2,#NET_DEVICEID
    jmp fn_begin
    if $ > 0A00h
    error "net.inc: page $9"
    endif

; ===========================================================================
    org 0A00h
; decode: up to DCHUNK of the reply's bytes. Clobbers A, r0-r7.
; r2 bytes left, r3 where the next one is, r4 the COBS block's to come,
; r5, r6 the sums, r7 the byte.
decode:
    call aim
    mov r0,#DLEFT
    mov a,@r0
    mov r2,a
    inc r0
    mov a,@r0
    mov r3,a
    inc r0
    mov a,@r0
    mov r4,a
    mov r0,#DS1
    mov a,@r0
    mov r5,a
    inc r0
    mov a,@r0
    mov r6,a
    mov r0,#DCNT
    mov @r0,#DCHUNK
dc_l:
    mov a,r2
    jz dc_out
    dec r2
    mov a,r3
    inc r3
    add a,#FN_R_DATA&0FFh
    call mb_get
    jz dc_end                   ; 0: a frame's end
    mov r7,a
    mov a,r4
    jz dc_code
    dec r4
    call d_byte
dc_n:
    mov r0,#DCNT
    mov a,@r0
    dec a
    mov @r0,a
    jnz dc_l
dc_out:
    mov r0,#DLEFT
    mov a,r2
    mov @r0,a
    inc r0
    mov a,r3
    mov @r0,a
    inc r0
    mov a,r4
    mov @r0,a
    mov r0,#DS1
    mov a,r5
    mov @r0,a
    inc r0
    mov a,r6
    mov @r0,a
    ret
dc_code:                        ; a block's code: the zero before it, unless
    mov a,r7                    ; it is the frame's first or comes after 255
    mov r4,a
    mov r0,#DFIRST
    mov a,@r0
    jz dk_1
    mov r7,#0
    call d_byte
dk_1:
    mov r0,#DFIRST
    mov @r0,#1
    dec r4
    mov a,r4
    xrl a,#254
    jnz dc_n
    mov @r0,#0
    jmp dc_n
dc_end:
    mov a,r2                    ; (kept over it)
    mov r0,#TMPI
    mov @r0,a
    call fr_end
    mov r0,#TMPI
    mov a,@r0
    mov r2,a
    mov r5,#0
    mov r6,#0
    mov r4,#0
    mov r0,#DFIRST
    mov @r0,#0
    inc r0                      ; (DN)
    mov @r0,#0
    jmp dc_n

; aim: POKE at the ring's place DIX. Clobbers A, r0-r2.
aim:
    mov r0,#DIX
    mov a,@r0
    orl a,#80h
    mov r2,#RING>>8
    FCALL poke_at
    ret
    if (DPOS<>DLEFT+1)||(DBLK<>DPOS+1)||(DN<>DFIRST+1)||(DS2<>DS1+1)
    error "net.inc: ram.inc's order has changed"
    endif
    if $ > 0B00h
    error "net.inc: page $A"
    endif

; ===========================================================================
    org 0B00h
; d_byte: the frame's next byte, r7. Clobbers A, r0, r1.
d_byte:
    mov a,r5                    ; s1 += b, s2 += s1 (mod 255: 256 is 1, 255
    add a,r7                    ; is 0)
    jnc db_1
    inc a
db_1:
    inc a
    jz db_2
    dec a
db_2:
    mov r5,a
    add a,r6
    jnc db_3
    inc a
db_3:
    inc a
    jz db_4
    dec a
db_4:
    mov r6,a
    mov r0,#DL2                 ; the last two
    mov a,r7
    xch a,@r0
    dec r0
    mov @r0,a
    mov r0,#DN
    mov a,@r0
    jb1 db_in                   ; 2 or 3
    inc @r0                     ; the type, the first of the payload
    jnz db_p1
    mov r0,#DTYPE
    mov a,r7
    mov @r0,a
    ret
db_p1:
    mov r0,#DP1
    mov a,r7
    mov @r0,a
    ret
db_in:
    jb0 db_ring
    inc @r0
    jmp db_p2
db_ring:
    mov r0,#DROOM
    mov a,@r0
    jz db_x
    dec a
    mov @r0,a
    mov r0,#FN_W_REGDATA
    mov a,r7
    movx @r0,a
    mov r0,#DIX
    inc @r0
    mov a,@r0
    anl a,#7Fh
    jnz db_x
db_aim:
    mov a,r2                    ; round the ring
    mov r1,a
    mov r0,#TMPI
    mov @r0,a
    call aim
    mov r0,#TMPI
    mov a,@r0
    mov r2,a
db_x:
    ret
db_p2:                          ; the third: a stream's place
    mov r0,#DP2
    mov a,r7
    mov @r0,a
    mov r0,#DROOM
    mov @r0,#0
    mov r0,#DTYPE
    mov a,@r0
    xrl a,#CS_STREAM
    jnz db_x
    mov r0,#DP1
    mov a,@r0
    mov r0,#EPOCH
    xrl a,@r0
    jnz db_x
    mov r0,#HAVE
    mov a,@r0
    xrl a,r7
    jnz db_x                    ; not what we want next
    mov a,r7
    mov r0,#DIX
    mov @r0,a
    cpl a                       ; the room: 128 - have + used
    inc a
    mov r0,#USED
    add a,@r0
    add a,#RINGLEN
    mov r0,#DROOM
    mov @r0,a
    jmp db_aim

; add255: A + r1, mod 255.
add255:
    add a,r1
    jnc ad_n
    inc a
ad_n:
    inc a
    jz ad_x
    dec a
ad_x:
    ret
    if (DL2<>DL1+1)
    error "net.inc: DL1, DL2"
    endif
    if $ > 0C00h
    error "net.inc: page $B"
    endif

; ===========================================================================
    org 0C00h
; fr_end: a frame has ended. The sums ran over the two sent as well, a and b:
; they are right if s1 = 2a + b and s2 = 2(2a + b). (After a: 2a, s2 + 2a;
; after b: 2a + b, and with s2 = b: b + 2a + 2a + b.) Clobbers A, r0-r7.
fr_end:
    mov r0,#DN
    mov a,@r0
    xrl a,#3
    jnz fe_x
    mov r0,#DL1
    mov a,@r0
    mov r1,a
    call add255
    mov r1,a
    inc r0
    mov a,@r0
    call add255
    mov r1,a
    xrl a,r5
    jnz fe_x
    mov a,r1
    call add255
    xrl a,r6
    jnz fe_x
    clr a                       ; good: the server lives
    xset QUIETL
    xset QUIETH
    xset NHELLO
    xorb NLINK,NL_HEARD
    mov r0,#DTYPE
    mov a,@r0
    xrl a,#CS_STREAM
    jz fe_stream
    xrl a,#CS_STREAM!CS_COMMIT
    jz fe_ack
    xrl a,#CS_COMMIT!CS_RESTART
    jz fe_again
fe_x:
    ret
fe_ack:
    mov r0,#DP1
    mov a,@r0
    mov r1,a
    xget ASEQ
    xrl a,r1
    jnz fe_x
    xset ASTAT
    ret
fe_stream:
    mov r0,#DP1
    mov a,@r0
    mov r0,#EPOCH
    xrl a,@r0
    jnz fe_x
    mov r0,#DP2
    mov a,@r0
    mov r0,#HAVE
    xrl a,@r0
    jnz fe_far
    mov r1,#DIX                 ; received: all but the sums
    mov a,@r1
    add a,#100h-2
    mov @r0,a
fe_nogap:
    xget NGAP
    anl a,#(~FL_GAP)&0FFh
    movx @r0,a
    ret
fe_far:                         ; behind what we have, or past it: a gap
    mov a,@r0
    cpl a
    inc a
    mov r0,#DP2
    add a,@r0
    jb7 fe_x
    xorb NGAP,FL_GAP
    ret
fe_again:                       ; the stream begins again
    mov r0,#DP1
    mov a,@r0
    mov r0,#EPOCH
    xrl a,@r0
    jz fe_x
    xrl a,@r0
    mov @r0,a
    mov r0,#HAVE
    mov @r0,#0
    mov r0,#USED
    mov @r0,#0
    clr a
    xset PWAIT
    xset PEND
    xset PLATE
    xset AIMON
    xset PTRK+TRKLEN-2
    xset PTRK+2*TRKLEN-2
    jmp fe_nogap

; tell_due: A not 0 if a report is due. Clobbers r0-r2.
tell_due:
    xget NGAP
    anl a,#FL_PING
    jnz td_x
    xget NTOLD
    mov r2,a
    xget NHELLO                 ; (not before HELLO is answered)
    jnz td_no
    mov a,r2
    add a,#100h-TELL_EVERY
    jnc td_no
    xget NTUSED
    mov r1,#USED
    xrl a,@r1
    jnz td_x
    xget NTHAVE
    mov r1,#HAVE
    xrl a,@r1
    jnz td_x
    mov a,r2
    add a,#100h-GAP_EVERY
    jnc td_no
    xget NGAP
    ret
td_no:
    clr a
td_x:
    ret
    if $ > 0D00h
    error "net.inc: page $C"
    endif

; ===========================================================================
    org 0D00h
    include "ghello.inc"        ; HELLOB
hello_end:
    if HB_NAME<>HB_ROOM+ROOM_LEN
    error "net.inc: HELLO's room and name"
    endif
; The frames, made in TXBUF: hello, action, tell. All end in send, r2 their
; bytes. Clobbers A, r0-r7.
hello:
    mov r1,#0
hl_l:
    mov a,r1
    add a,#HELLOB&0FFh
    movp a,@a
    movx @r1,a
    inc r1
    mov a,r1
    xrl a,#HB_LEN
    jnz hl_l
    mov r2,#ROOM_LEN+NAME_LEN   ; the room and the name are one after the
    mov r1,#TXBUF+HB_ROOM       ; other here and there
    mov r3,#ROOM&0FFh
hl_r:
    mov a,r3
    FCALL p4_get
    movx @r1,a
    inc r1
    inc r3
    djnz r2,hl_r
    mov r1,#EPOCH
    mov a,@r1
    xset TXBUF+HB_NONCE
    mov r1,#MODE
    mov a,@r1
    jb7 hl_pal
    jmp hl_go
hl_pal:
    mov a,#50
    xset TXBUF+HB_HZ
hl_go:
    mov r2,#HB_LEN
    jmp send

action:
    mov r1,#TXBUF
    mov a,#SC_ACT
    movx @r1,a
    inc r1
    xget ASEQ
    movx @r1,a
    inc r1
    mov r0,#AACT
    mov r2,#4
ac_l:
    movx a,@r0
    movx @r1,a
    inc r0
    inc r1
    djnz r2,ac_l
    mov r2,#6
    jmp send

tell:
    mov a,#SC_STREAM
    xset TXBUF
    mov r1,#EPOCH
    mov a,@r1
    xset TXBUF+1
    mov r1,#USED
    mov a,@r1
    xset TXBUF+2
    xset NTUSED
    mov r1,#HAVE
    mov a,@r1
    xset TXBUF+3
    xset NTHAVE
    xget NGAP
    xset TXBUF+4
    anl a,#FL_GAP
    xset NGAP
    clr a
    xset NTOLD
    mov r2,#5
    jmp send
    if $ > 0E00h
    error "net.inc: page $D"
    endif

; ===========================================================================
    org 0E00h
; send: the r2 bytes in TXBUF: their sums after them, a WRITE of it all as
; COBS and a 0.
send:
    mov r3,#0
    mov r5,#0
    mov r0,#TXBUF
    mov a,r2
    mov r4,a
sd_s:
    movx a,@r0
    mov r1,a
    mov a,r3
    call add255
    mov r3,a
    mov r1,a
    mov a,r5
    call add255
    mov r5,a
    inc r0
    djnz r4,sd_s
    mov a,r3
    movx @r0,a
    inc r0
    mov a,r5
    movx @r0,a
    mov a,r2
    add a,#2
    mov r5,a                    ; r5 its bytes
    mov r3,#NC_WRITE
    mov r4,#1
    call net_begin
    mov a,r5
    add a,#2
    mov r6,a
    mov a,r5
    mov r3,a
    mov r5,#0
    call fn_par2
    mov r1,#TXBUF               ; COBS: each run up to a zero: its length + 1,
sd_run:                         ; then it. r1 where, r3 bytes left
    mov r2,#1
    mov a,r1
    mov r4,a
sd_scan:
    mov a,r3
    jz sd_emit
    dec r3
    movx a,@r1
    inc r1
    jz sd_zero
    inc r2
    jmp sd_scan
sd_zero:
    call sd_out
    mov a,r3                    ; (a zero at the end: one more empty run)
    jnz sd_run
    mov a,#1
    call fn_tx
    jmp sd_end
sd_emit:
    call sd_out
sd_end:
    clr a
    call fn_tx
    mov r7,#NK_WRITE
    jmp post_go
sd_out:                         ; r2, then its r2-1 bytes from r4
    mov a,r2
    call fn_tx
so_l:
    dec r2
    mov a,r2
    jz so_x
    mov a,r1
    xch a,r4
    mov r1,a
    movx a,@r1
    call fn_tx
    inc r1
    mov a,r1
    xch a,r4
    mov r1,a
    jmp so_l
so_x:
    ret

; fn_par2: a two-byte parameter, r6 (low) r5 (high). Clobbers A, r0.
fn_par2:
    mov a,#2
    call fn_tx
    mov a,r6
    call fn_tx
    mov a,r5
    jmp fn_tx

    include "mail.inc"
    if $ > 0F00h
    error "net.inc: page $E"
    endif

    PAGE_TAIL
