; main.asm -- the flow before a game (the Astrocade client's main.inc): the title, the name if
; there is none, the room (from key 0x13, or the room list), the waiting room. A game itself
; is M2 and on: it shows a note.
main:   call    akload                  ; the name, the server and table
app:    call    farcall
        defb    1
        defw    title
        ld      a,(myname)              ; a name: done, else ask
        or      a
        jr      nz,ap1
        call    farcall
        defb    1
        defw    namein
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
        call    farcall
        defb    1
        defw    roomlist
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
rewait: ld      a,S_FIELD-1             ; (back in the room after a game: the same link, no new HELLO)
        ld      (shown),a
        call    farcall
        defb    1
        defw    wroom
        or      a
        jr      z,left                  ; 0: left
        cp      2
        jp      z,started               ; 2: a game began
        push    af
        call    sclose
        pop     af
        cp      3
        jr      z,refused               ; 3: the server said no
        ld      hl,s_lost               ; 1: the link lost
        cp      1
        jr      z,wmsg
        ld      hl,s_noans              ; 4: no answer
        cp      4
        jr      z,wmsg
        ld      hl,s_update             ; 5: its catalog isn't ours
wmsg:   call    msg
        jp      app
refused: ld     a,(nerr)                ; (src/main.c's play_room: what it said)
        ld      hl,s_update
        cp      ERR_VERSION
        jr      z,wmsg
        ld      hl,s_notserved
        cp      ERR_CAPS
        jr      z,wmsg
        ld      hl,s_full
        cp      ERR_FULL
        jr      z,rfgone
        ld      hl,s_noroom
rfgone: push    hl                      ; the room is gone or full: forget it, the list next time
        call    clrroom
        pop     hl
        jr      wmsg
left:   call    clrroom                 ; the room forgotten: the list next time
        jp      app
started: ld     a,$FF                   ; 2: a game began: the screen follows the phase
        ld      (scr),a
pl1:    call    frame
        call    nstep
        ld      a,(nevt)
        and     EV_LOST|EV_ERROR|EV_NOANS
        jr      nz,pl9
        ld      a,(nevt)                ; a new state: the tanks and the HUD again
        and     EV_STATE
        call    nz,field_update
        call    items_tick              ; the items line / defence window
        call    aim_tick                ; our turn: the disc aims, FIRE shoots
        ld      a,(segrdy)              ; a segment whole: play it (the server holds for our D)
        or      a
        call    nz,play_seg
        ld      hl,ST_V+OFF_PHASE       ; the phase's screen: the shop (a note: M4's), the field
        call    vget                    ;  while a round is on (defence, aim, the shot)
        or      a                       ; the room again: the game is over
        jr      z,pl_over
        cp      PH_SHOP
        jr      z,pl_shop
        cp      PH_DEFENSE
        jr      c,pl_shop
        cp      PH_ROUNDEND
        jr      nc,pl_res
        ld      b,S_FIELD
pl2:    ld      a,(scr)
        cp      b
        jr      z,pl1
        ld      a,b
        ld      (scr),a
        or      a
        jr      nz,pl3
        ld      hl,s_wait2              ; not the field: a note
        call    msg0
        jr      pl1
pl3:    call    field_enter
        jr      pl1
pl_shop: ld     a,2                     ; (scr 2: in the shop; 4: results)
        ld      (scr),a
        call    farcall                 ; the shop (a screen of its own, till the phase moves on)
        defb    2
        defw    shop
        jr      pl_scr
pl_res: ld     a,4
        ld      (scr),a
        call    farcall                 ; round over, game over
        defb    2
        defw    results
pl_scr: push   af
        call    _snd_stop               ; (the field has the tune's RAM: stopped before it)
        pop     af
        or      a
        jr      nz,pl9                  ; the link lost
        xor     a
        ld      (scr),a                 ; the field again when a round is on
        jp      pl1
pl_over: ld     hl,s_over               ; the game is over: back to the waiting room
        call    msg
        jp      rewait
pl9:    call    sclose
        ld      hl,s_lost
        call    msg
        jp      app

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
s_noans: defb   "NO ANSWER", 0
s_over: defb    "GAME OVER", 0
s_wait2: defb   "THE SHOP (M4)...", 0
s_update: defb  "UPDATE FUJIBARRAGE", 0
s_notserved: defb "THIS MACHINE ISN'T SERVED", 0
s_full: defb    "THE ROOM IS FULL", 0
s_noroom: defb  "NO SUCH ROOM", 0
s_game: defb    "THE GAME STARTS (M2)", 0
