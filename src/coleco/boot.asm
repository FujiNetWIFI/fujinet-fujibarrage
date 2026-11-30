; boot.asm -- the appkeys (the name, the server and table) and the socket. Fixed code.
; (the Astrocade client's p_boot.inc in z80asm)

; midle: the link's transaction, if one is out, answered first (a new one is never posted
; over it): up to 4 s of frames. Clobbers A, BC, DE, HL.
midle:  ld      a,(nkind)
        or      a
        ret     z
        ld      b,240
mid1:   call    mdone
        jr      z,mid2
        push    bc
        call    wait1
        pop     bc
        djnz    mid1
mid2:   xor     a
        ld      (nkind),a
        ret

; akload: myname = key 0, letters and digits up to 8, upper-cased (NUL padded); srvtbl and
; FL_ROOM from key 0x13 ("tcp://host:port/?table=id": the id).
akload: ld      hl,myname               ; (myname, then srvtbl)
        ld      b,NAME_LEN+1+TABLE_LEN+1
akl0:   ld      (hl),0
        inc     hl
        djnz    akl0
        ld      a,(flags)
        and     $FF-FL_ROOM
        ld      (flags),a
        ld      b,AKNAME                ; the name
        call    akread
        jr      z,akl3
        ld      b,a                     ; B: the key's bytes left
        ld      hl,FNRDATA+2
        ld      de,myname
        ld      c,NAME_LEN
akl1:   ld      a,(hl)
        inc     hl
        call    upalnum
        jr      z,akl2
        ld      (de),a
        inc     de
        dec     c
        jr      z,akl2a
akl2:   djnz    akl1
akl2a:  call    akclose
akl3:   ld      b,AKROOM                ; the server: its table, if it has one
        call    akread
        cp      5
        jr      nc,akl3b
        or      a                       ; (4 bytes or fewer: none; 0 is closed already)
        ret     z
        jp      akclose
akl3b:  ld      b,a
        ld      hl,FNRDATA+2
akl4:   ld      a,(hl)                  ; to the "="
        inc     hl
        cp      '='
        jr      z,akl5
        djnz    akl4
        jr      akl8
akl5:   ld      de,srvtbl
        ld      c,TABLE_LEN
akl6:   dec     b
        jr      z,akl7
        ld      a,(hl)
        inc     hl
        call    upalnum
        jr      z,akl7
        cp      'A'                     ; a letter: lower case
        jr      c,akl6a
        add     a,$20
akl6a:  ld      (de),a
        inc     de
        dec     c
        jr      nz,akl6
akl7:   ld      a,(srvtbl)
        or      a
        jr      z,akl8
        ld      a,(flags)
        or      FL_ROOM
        ld      (flags),a
akl8:   jp      akclose

; upalnum: A upper-cased if a letter; 0 (Z) if not a letter or a digit.
upalnum: cp     'a'
        jr      c,upa1
        cp      'z'+1
        jr      nc,upa9
        sub     $20                     ; (NZ)
        ret
upa1:   cp      'A'
        jr      c,upa2
        cp      'Z'+1
        jr      nc,upa9
        or      a
        ret
upa2:   cp      '0'
        jr      c,upa9
        cp      '9'+1
        jr      nc,upa9
        or      a
        ret
upa9:   xor     a
        ret

; ---- the socket ---------------------------------------------------------------------
; sclose: CLOSE (a NAK is fine: nothing was open), the link down.
sclose: call    midle
        ld      e,NCCLOSE
        ld      l,0
        call    mstartn
        call    mgo
        xor     a
        ld      (nlink),a
        ld      (nkind),a
        ret

; sopen: the socket: CLOSE first (a reset leaves the cart's open), then OPEN
; "N:TCP://host:port/" (read and write) -- from key 0x13 (FL_ROOM), else defspec.
; A = 1 open (nlink), 0 not.
sopen:  call    sclose
        ld      a,(flags)
        and     FL_ROOM
        jr      nz,sok
        call    sobegin
        ld      hl,defspec
        call    fntxstr
        jr      sogo
sok:    ld      b,AKROOM                ; the key again: its reply holds the URL
        call    akread
        jr      z,sofail
        ld      (t2),a                  ; t2: its length
        call    sobegin
        call    speckey
sogo:   call    mgo
        jr      nz,sofail1
        ld      a,(flags)               ; (the key, if read, closed after)
        and     FL_ROOM
        call    nz,akclose
        ld      a,NL_LINK
        ld      (nlink),a
        ld      a,1
        ret
sofail1: ld     a,(flags)
        and     FL_ROOM
        call    nz,akclose
sofail: xor     a
        ld      (nlink),a
        ret
; sobegin: OPEN: read and write, no translation.
sobegin: ld     e,NCOPEN
        ld      l,2
        call    mstartn
        ld      a,NMRDWR
        call    fnparb
        xor     a
        jp      fnparb

; speckey: "N:" + the key's URL (in the reply from 2, t2 bytes) up to its "?" (a "/" before
; it dropped), upper-cased; ":9913" if it has no port; then "/".
speckey: ld     hl,FNRDATA+2            ; its end: t2 bytes, or the "?"
        ld      a,(t2)
        ld      b,a
        ld      c,0
sk1:    ld      a,b
        or      a
        jr      z,sk2
        ld      a,(hl)
        or      a
        jr      z,sk2
        cp      '?'
        jr      z,sk2
        inc     hl
        inc     c
        dec     b
        jr      sk1
sk2:    ld      a,c                     ; C: the URL's characters
        or      a
        jr      z,sk3
        dec     hl                      ; a "/" last: dropped
        ld      a,(hl)
        cp      '/'
        jr      nz,sk3
        dec     c
sk3:    ld      a,'N'
        call    fntxbyt
        ld      a,':'
        call    fntxbyt
        ld      b,0                     ; B: its colons
        ld      hl,FNRDATA+2
        ld      a,c
        or      a
        jr      z,sk6
sk4:    ld      a,(hl)
        inc     hl
        cp      ':'
        jr      nz,sk5
        inc     b
sk5:    cp      'a'                     ; a..z up
        jr      c,sk5a
        cp      'z'+1
        jr      nc,sk5a
        sub     $20
sk5a:   call    fntxbyt
        dec     c
        jr      nz,sk4
sk6:    ld      a,b                     ; "tcp://host": one colon, no port
        cp      2
        jr      nc,sk8
        ld      hl,sport
        call    fntxstr
sk8:    ld      a,'/'
        jp      fntxbyt
sport:  defb    ":9913", 0

; ---- writing keys ---------------------------------------------------------------------
; akwrite: open key B to write, the WRITE begun (the caller streams the data into the TX,
; then akgo). Z when it opened.
akwrite: ld     c,1
        call    akopen
        ret     nz
        ld      e,FCWKEY
        ld      l,0
        call    mstartf
        xor     a
        ret
; akgo: the WRITE sent, the key closed.
akgo:   call    mgo
        jp      akclose

; savenm: key 0 = myname.
savenm: ld      b,AKNAME
        call    akwrite
        ret     nz
        ld      hl,myname
        ld      b,NAME_LEN
svn1:   ld      a,(hl)
        or      a
        jr      z,svn2
        call    fntxbyt
        inc     hl
        djnz    svn1
svn2:   jp      akgo

; saveroom: key 0x13 = the build's server + srvtbl, if the key isn't ours already.
saveroom: ld    a,(flags)
        and     FL_ROOM
        ret     nz
        ld      b,AKROOM
        call    akwrite
        ret     nz
        ld      hl,defurl               ; "tcp://host:port/?table="
        call    fntxstr
        ld      hl,srvtbl               ; the table
        ld      b,ROOM_LEN
svr3:   ld      a,(hl)
        or      a
        jr      z,svr4
        call    fntxbyt
        inc     hl
        djnz    svr3
svr4:   call    akgo
        ld      a,(flags)
        or      FL_ROOM
        ld      (flags),a
        ret

; clrroom: key 0x13 emptied; no table.
clrroom: ld     b,AKROOM
        call    akwrite
        call    z,akgo
        xor     a
        ld      (srvtbl),a
        ld      a,(flags)
        and     $FF-FL_ROOM
        ld      (flags),a
        ret

        INCLUDE "server.inc"            ; defspec, defurl: the build's server (tools/coleco/build.sh)
