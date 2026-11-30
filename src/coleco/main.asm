; main.asm -- M1's hello: the cart found, its protocol, the appkeys (the name, the
; server), a far call into pages 0 and 1.
main:   ld      de,1*256+2
        call    txt_begin
        ld      hl,s_title
        call    tx_str
        call    txt_end
        ld      de,3*256+2
        call    txt_begin
        ld      hl,s_proto
        call    tx_str
        ld      a,(FNPVER)
        call    tx_hex
        call    txt_end
        ld      de,5*256+2              ; pages
        call    txt_begin
        call    farcall
        defb    0
        defw    p0_hello
        call    txt_end
        ld      de,6*256+2
        call    txt_begin
        call    farcall
        defb    1
        defw    p1_hello
        call    txt_end
        ld      de,8*256+2              ; key 0: the name
        call    txt_begin
        ld      hl,s_name
        call    tx_str
        call    txt_end
        ld      b,AKNAME
        call    akread
        ld      de,8*256+8
        call    show_key
        ld      de,10*256+2             ; key 13h: the server
        call    txt_begin
        ld      hl,s_room
        call    tx_str
        call    txt_end
        ld      b,AKROOM
        call    akread
        ld      de,10*256+8
        call    show_key
        ld      de,12*256+2
        call    txt_begin
        ld      hl,s_done
        call    tx_str
        call    txt_end
mhalt:  halt
        jr      mhalt

; show_key: akread's A bytes (the window, FNRDATA+2) at row D, column E (none: "-"),
; the key closed
show_key:
        push    af
        call    txt_begin
        pop     af
        or      a
        jr      nz,sk1
        ld      a,'-'
        call    tx_put
        jr      sk9
sk1:    ld      b,a
        ld      hl,FNRDATA+2
sk2:    ld      a,(hl)
        inc     hl
        call    tx_put
        djnz    sk2
sk9:    call    txt_end
        jp      akclose

s_title: defb   "FUJIBARRAGE  COLECOVISION M1", 0
s_proto: defb   "CART PROTOCOL ", 0
s_name: defb    "NAME:", 0
s_room: defb    "ROOM:", 0
s_done: defb    "DONE", 0
