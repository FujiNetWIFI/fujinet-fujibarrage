; main.asm -- the flow before a game (the Astrocade client's main.inc): the title, the name if
; there is none, the room (from key 0x13, or the room list), the waiting room. A game itself
; is M2 and on: it shows a note.
main:   call    akload                  ; the name, the server and table
app:    call    title
        ld      a,(myname)              ; a name: done, else ask
        or      a
        jr      nz,ap1
        call    namein
        call    savenm
ap1:    ld      a,(flags)               ; a room kept (key 0x13): join it, else list the rooms
        and     FL_ROOM
        jr      nz,join
        ld      hl,s_conn
        call    msg0
        call    sopen
        or      a
        jr      nz,ap2
        ld      hl,s_nosock
        call    msg
        jr      app
ap2:    call    ninit
        call    roomlist
        or      a
        jr      nz,ap3
        call    sclose
        ld      hl,s_nolist
        call    msg
        jr      app
ap3:    call    saveroom                ; the room kept
join:   ld      hl,s_join
        call    msg0
        call    sopen
        or      a
        jr      nz,ap4
        ld      hl,s_nosock
        call    msg
        jr      app
ap4:    ld      a,S_FIELD-1             ; (not the field: no script is waiting)
        ld      (shown),a
        call    nhello
        call    wroom
        or      a
        jr      z,left                  ; 0: left
        cp      1
        jr      nz,started
        call    sclose                  ; 1: the link lost
        ld      hl,s_lost
        call    msg
        jr      app
left:   call    clrroom                 ; the room forgotten: the list next time
        jr      app
started: ld     hl,s_game               ; 2: a game began (M2's)
        call    msg0
mhalt:  halt
        jr      mhalt

; msg0: HL = a string, centred on a cleared screen, no wait
msg0:   push    hl
        call    txt_clear
        ld      a,ST_LABEL
        call    tx_style
        pop     hl
        ld      d,11
        jp      txt_ctr

s_conn: defb    "CONNECTING...", 0
s_join: defb    "JOINING...", 0
s_nosock: defb  "NO SOCKET", 0
s_nolist: defb  "NO ROOM LIST", 0
s_lost: defb    "LINK LOST", 0
s_game: defb    "THE GAME STARTS (M2)", 0
