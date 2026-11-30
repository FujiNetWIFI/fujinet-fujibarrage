; shop.asm -- image page 2: the catalog (in ROM: item names, prices, bundles), the shop and the
; results screens (round over, game over). Each screen is a loop of its own, run (farcalled from
; main.asm) while the phase is its phase: A = 0 the phase moved on, 1 the link lost.
; Variables: the field codec's block (idle while a text screen is up), offsets below $A0.
        SECTION code_p2
        org     $C000

        defc    n32 = fldvars           ; a 32-bit number (dec32 uses it up)
        defc    p32 = fldvars+4         ; a price
        defc    dcnt = fldvars+8
        defc    dtp = fldvars+9
        defc    dbp = fldvars+11
        defc    dbuf = fldvars+13       ; 12 bytes: a number's digits, NUL-ended
        defc    shsel = fldvars+25      ; the cursor's position in the list
        defc    shtop = fldvars+26      ; the list's first row
        defc    shn = fldvars+27        ; how many are listed
        defc    shhold = fldvars+28     ; frames an up/down is held
        defc    shdirty = fldvars+29
        defc    shmsg = fldvars+30      ; 1 not enough cash
        defc    shid = fldvars+31
        defc    shdone = fldvars+32     ; the seat is done (or a spectator): 1 done, 2 spectating
        defc    armsv = fldvars+33      ; the room's arms level
        defc    shrow = fldvars+34
        defc    shown_ct = fldvars+35   ; the owned count of the row being drawn
        defc    SHROWS = 18             ; the list's rows (3 .. 20)

; ---- the catalog --------------------------------------------------------------------------------
; ci_rec: A = an item -> HL = its record (kind, arms, bundle, price x3, DW name). Clobbers DE.
ci_rec: ld      l,a
        ld      h,0
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      de,CITEMS
        add     hl,de
        ret

; dec32: n32 as decimal text in dbuf (NUL-ended, no leading zeros); B = its length. n32 is used up.
dec32:  ld      hl,d32t
        ld      (dtp),hl
        ld      hl,dbuf
        ld      (dbp),hl
        ld      b,10                    ; the digits left
        ld      c,0                     ; started
d3l:    push    bc
        xor     a
d3c:    ld      (dcnt),a
        ld      hl,(dtp)
        ld      de,n32
        ld      b,4
        or      a
d3s:    ld      a,(de)
        sbc     a,(hl)
        ld      (de),a
        inc     de
        inc     hl
        djnz    d3s
        jr      c,d3b
        ld      a,(dcnt)
        inc     a
        jr      d3c
d3b:    ld      hl,(dtp)                ; too far: add it back
        ld      de,n32
        ld      b,4
        or      a
d3a:    ld      a,(de)
        adc     a,(hl)
        ld      (de),a
        inc     de
        inc     hl
        djnz    d3a
        ld      (dtp),hl
        pop     bc
        ld      a,(dcnt)
        or      c                       ; a digit once one has started, and the last always
        jr      nz,d3w
        ld      a,b
        cp      1
        jr      nz,d3n
d3w:    ld      c,1
        ld      a,(dcnt)
        add     a,'0'
        ld      hl,(dbp)
        ld      (hl),a
        inc     hl
        ld      (dbp),hl
d3n:    djnz    d3l
        ld      hl,(dbp)
        ld      (hl),0
        ld      de,dbuf
        or      a
        sbc     hl,de
        ld      b,l
        ret
d32t:   defw    1000000000 % 65536, 1000000000 / 65536
        defw    100000000 % 65536, 100000000 / 65536
        defw    10000000 % 65536, 10000000 / 65536
        defw    1000000 % 65536, 1000000 / 65536
        defw    100000 % 65536, 100000 / 65536
        defw    10000, 0
        defw    1000, 0
        defw    100, 0
        defw    10, 0
        defw    1, 0

; getn32: HL = a VRAM address of a 32-bit value (little-endian) -> n32
getn32: ld      de,n32
        ld      b,4
gn1:    call    vget
        ld      (de),a
        inc     de
        inc     hl
        djnz    gn1
        ret

; tx_dec: the number in dbuf (length B) right-aligned in C cells
tx_dec: ld      a,c
        sub     b
        jr      nc,td1
        xor     a
td1:    ld      b,a                     ; the padding (tx_put uses C)
        or      a
        jr      z,td3
td2:    ld      a,' '
        call    tx_put
        djnz    td2
td3:    ld      hl,dbuf
        jp      tx_str

; at_num: A = a number (0-99) at row D, column E
at_num: push    af
        call    txt_begin
        pop     af
        call    tx_num
        jp      txt_end

; ---- the shop ----------------------------------------------------------------------------------
; shcount: the arms level and how many items it lists (ids 1 up whose arms level is at most it)
shcount: ld     hl,ST_V+OFF_SETTINGS+SET_ARMS
        call    vget
        ld      (armsv),a
        ld      c,0                     ; the item
        ld      b,0                     ; counted
sc1:    inc     c
        ld      a,c
        cp      N_ITEMS
        jr      z,sc3
        call    ci_rec
        inc     hl
        ld      a,(armsv)
        cp      (hl)
        jr      c,sc1
        inc     b
        jr      sc1
sc3:    ld      a,b
        ld      (shn),a
        ret

; nthitem: A = a position in the list -> A = its item
nthitem: ld     b,a
        ld      c,0
nth1:    inc     c
        ld      a,c
        call    ci_rec
        inc     hl
        ld      a,(armsv)
        cp      (hl)
        jr      c,nth1
        ld      a,b
        or      a
        jr      z,nth2
        dec     b
        jr      nth1
nth2:    ld      a,c
        ret

shop:   ld      a,S_FIELD-1             ; (no G frame is for this screen)
        ld      (shown),a
        call    txt_clear
        ld      a,ST_LABEL
        call    tx_style
        ld      d,2
        ld      e,0
        ld      hl,s_shhead
        call    txt_at
        ld      d,22
        ld      e,0
        ld      hl,s_shkeys
        call    txt_at
        xor     a
        ld      (shsel),a
        ld      (shtop),a
        ld      (shhold),a
        ld      (shmsg),a
        call    shcount
        ld      a,1
        ld      (shdirty),a
sh1:    call    frame
        call    nstep
        ld      a,(nevt)
        and     EV_LOST|EV_ERROR|EV_NOANS
        jr      z,sh2
        ld      a,1
        ret
sh2:    ld      hl,ST_V+OFF_PHASE
        call    vget
        cp      PH_SHOP
        jr      z,sh3
        xor     a
        ret
sh3:    ld      a,(nevt)
        and     EV_STATE
        jr      z,sh4
        call    shcount
        ld      a,1
        ld      (shdirty),a
sh4:    call    shwho
        ld      a,(shdone)
        or      a
        call    z,shinput
        ld      a,(shdirty)
        or      a
        call    nz,shdraw
        jr      sh1

; shwho: shdone = 2 a spectator, 1 we are done, 0 we choose
shwho:  ld      hl,ST_V+OFF_MY_SEAT
        call    vget
        cp      SEATS
        ld      b,2
        jr      nc,shw2
        call    seat_v
        ld      de,P_FLAGS
        add     hl,de
        call    vget
        and     PF_DONE
        ld      b,0
        jr      z,shw2
        ld      b,1
shw2:   ld      a,(shdone)
        cp      b
        jr      z,shw3
        ld      a,1
        ld      (shdirty),a
shw3:   ld      a,b
        ld      (shdone),a
        ret

; shinput: the stick moves the cursor (held: it repeats), FIRE buys, LEFT sells, # is done
shinput: ld     a,(shn)
        or      a
        ret     z
        ld      a,(indir)
        and     D_UP|D_DOWN
        jr      nz,si1
        ld      (shhold),a
        jr      si5
si1:    ld      c,a
        ld      a,(shhold)
        inc     a
        jr      z,si1a
        ld      (shhold),a
si1a:   cp      1
        jr      z,si2
        cp      16
        jr      c,si5
        and     3
        jr      nz,si5
si2:    ld      a,(shsel)
        bit     0,c
        jr      z,si3
        or      a
        jr      z,si5
        dec     a
        jr      si4
si3:    inc     a
        ld      hl,shn
        cp      (hl)
        jr      z,si5
si4:    ld      (shsel),a
        ld      hl,shtop                ; scrolled to keep it in view
        cp      (hl)
        jr      nc,si4a
        ld      (hl),a
si4a:   ld      a,(shtop)
        add     a,SHROWS
        ld      b,a
        ld      a,(shsel)
        cp      b
        jr      c,si4b
        sub     SHROWS-1
        ld      (shtop),a
si4b:   xor     a
        ld      (shmsg),a
        inc     a
        ld      (shdirty),a
si5:    ld      a,(evbtn)
        or      a
        jr      nz,sh_buy
        ld      a,(prvdir)              ; LEFT pushed: sell one
        cpl
        ld      b,a
        ld      a,(indir)
        and     b
        and     D_LEFT
        jr      nz,sh_sell
        ld      a,(evkey)
        cp      K_ENT
        ret     nz
        ld      b,ACT_DONE
        ld      c,0
        jp      actq

sh_buy: ld      a,(shsel)
        call    nthitem
        ld      (shid),a
        call    ci_rec
        inc     hl
        inc     hl
        inc     hl                      ; the price: 3 bytes
        ld      de,p32
        ld      bc,3
        ldir
        xor     a
        ld      (p32+3),a
        ld      hl,ST_V+OFF_CASH
        call    getn32
        ld      hl,p32                  ; cash - price
        ld      de,n32
        ld      b,4
        or      a
sb1:    ld      a,(de)
        sbc     a,(hl)
        inc     de
        inc     hl
        djnz    sb1
        jr      nc,sb2
        ld      a,1                     ; not enough
        ld      (shmsg),a
        ld      (shdirty),a
        ret
sb2:    xor     a
        ld      (shmsg),a
        ld      a,(shid)
        ld      (aargs),a
        ld      a,1
        ld      (aargs+1),a
        ld      b,ACT_BUY
        ld      c,2
        jp      actq

sh_sell: ld     a,(shsel)
        call    nthitem
        ld      (shid),a
        ld      e,a
        ld      d,0
        ld      hl,ST_V+OFF_INV
        add     hl,de
        call    vget
        or      a
        ret     z
        ld      a,(shid)
        ld      (aargs),a
        ld      a,1
        ld      (aargs+1),a
        ld      b,ACT_SELL
        ld      c,2
        jp      actq

; shdraw: the heading, the cash, the clock, the list, the message, the last line
shdraw: xor     a
        ld      (shdirty),a
        ld      a,ST_LABEL
        call    tx_style
        ld      hl,ST_V+OFF_TIMER
        call    vget
        ld      (t0),a
        ld      hl,ST_V+OFF_ROUND
        call    vget
        inc     a
        ld      (t1),a
        ld      d,0
        ld      e,0
        call    txt_begin
        ld      hl,s_shop
        call    tx_str
        ld      a,(t1)
        call    tx_num
        ld      a,' '
        call    tx_put
        ld      hl,s_stime
        call    tx_str
        ld      a,(t0)
        call    tx_num
        call    txt_end
        ld      hl,ST_V+OFF_CASH        ; the cash
        call    getn32
        call    dec32
        push    bc
        ld      d,1
        ld      e,0
        call    txt_begin
        ld      hl,s_cash
        call    tx_str
        pop     bc
        ld      c,b
        call    tx_dec
        ld      a,' '
        call    tx_put
        ld      a,' '
        call    tx_put
        call    txt_end
        xor     a
        ld      (shrow),a
sd1:    ld      a,(shrow)
        call    shline
        ld      hl,shrow
        inc     (hl)
        ld      a,(hl)
        cp      SHROWS
        jr      nz,sd1
        ld      d,21                    ; the message
        ld      e,0
        ld      a,(shmsg)
        ld      hl,s_blank32
        or      a
        jr      z,sd2
        ld      hl,s_broke
sd2:    ld      b,32
        ld      a,ST_NORM
        call    tx_style
        ld      a,(shmsg)
        or      a
        jr      z,sd2a
        ld      a,ST_HI
        call    tx_style
sd2a:   call    txt_atn
        ld      a,ST_LABEL
        call    tx_style
        ld      a,(shdone)
        ld      hl,s_choose
        or      a
        jr      z,sd3
        ld      hl,s_sdone
        cp      1
        jr      z,sd3
        ld      hl,s_spect
sd3:    ld      d,23
        ld      e,0
        ld      b,32
        jp      txt_atn

; shline: A = a row of the list (0 up): drawn at 3 + that
shline: ld      c,a
        ld      a,(shtop)
        add     a,c
        ld      hl,shn
        cp      (hl)
        jr      c,sl1
        ld      a,c                     ; past the end: blank
        add     a,3
        ld      d,a
        ld      e,0
        ld      hl,s_blank32
        ld      b,32
        ld      a,ST_NORM
        call    tx_style
        jp      txt_atn
sl1:    ld      (t0),a                  ; the position
        ld      a,c
        add     a,3
        ld      (t1),a                  ; the row
        ld      a,(t0)
        call    nthitem
        ld      (shid),a
        ld      e,a                     ; how many we own
        ld      d,0
        ld      hl,ST_V+OFF_INV
        add     hl,de
        call    vget
        ld      (shown_ct),a
        ld      a,(shid)
        call    ci_rec
        ld      de,sbuf
        ld      bc,8
        ldir                            ; kind, arms, bundle, price x3, name ptr
        xor     a
        ld      (sbuf+8),a
        ld      hl,sbuf+3               ; the price as decimal text
        ld      de,n32
        ld      bc,3
        ldir
        xor     a
        ld      (n32+3),a
        call    dec32
        ld      a,(t1)
        ld      d,a
        ld      e,0
        ld      a,ST_NORM
        call    tx_style
        ld      a,(t0)                  ; the cursor?
        ld      hl,shsel
        cp      (hl)
        jr      nz,sl2
        ld      a,ST_HI
        call    tx_style
sl2:    push    bc
        call    txt_begin
        pop     bc
        ld      a,(t0)
        ld      hl,shsel
        cp      (hl)
        ld      a,' '
        jr      nz,sl3
        ld      a,'>'
sl3:    call    tx_put
        ld      hl,(sbuf+6)             ; the name
        push    bc
        ld      b,13
        call    tx_n
        pop     bc
        ld      a,' '
        call    tx_put
        ld      c,7
        call    tx_dec
        ld      a,' '
        call    tx_put
        ld      a,'X'
        call    tx_put
        ld      a,(sbuf+2)
        call    tx_num
        ld      a,' '
        call    tx_put
        ld      a,' '
        call    tx_put
        ld      a,(shown_ct)             ; owned: blank for none
        or      a
        jr      nz,sl4
        ld      a,' '
        call    tx_put
        ld      a,' '
        call    tx_put
        jr      sl5
sl4:    call    tx_num
sl5:    ld      a,' '
        call    tx_put
        ld      a,' '
        call    tx_put
        jp      txt_end

; ---- round over, game over ----------------------------------------------------------------------
results: ld     a,S_FIELD-1
        ld      (shown),a
        call    txt_clear
        ld      a,1
        ld      (shdirty),a
rs1:    call    frame
        call    nstep
        ld      a,(nevt)
        and     EV_LOST|EV_ERROR|EV_NOANS
        jr      z,rs2
        ld      a,1
        ret
rs2:    ld      hl,ST_V+OFF_PHASE
        call    vget
        cp      PH_ROUNDEND
        jr      z,rs3
        cp      PH_GAMEOVER
        jr      z,rs3
        xor     a
        ret
rs3:    ld      a,(nevt)
        and     EV_STATE
        jr      z,rs4
        ld      a,1
        ld      (shdirty),a
rs4:    ld      a,(shdirty)
        or      a
        call    nz,rsdraw
        jr      rs1

rsdraw: xor     a
        ld      (shdirty),a
        ld      hl,ST_V+OFF_PHASE       ; the heading
        call    vget
        ld      hl,s_rover
        cp      PH_GAMEOVER
        jr      nz,rd1
        ld      hl,s_gover
rd1:    ld      a,ST_LABEL
        call    tx_style
        ld      d,0
        call    txt_ctr
        ld      hl,ST_V+OFF_RESULT      ; the winner
        call    vget
        cp      SEATS
        jr      c,rd2
        ld      hl,s_nowin
        ld      d,2
        ld      a,ST_NORM
        call    tx_style
        ld      b,32
        ld      e,0
        call    txt_atn
        jr      rd4
rd2:    call    seat_v
        ld      de,sbuf
        ld      b,8
rd3:    call    vget
        ld      (de),a
        inc     de
        inc     hl
        djnz    rd3
        xor     a
        ld      (de),a
        ld      hl,ST_V+OFF_PHASE
        call    vget
        ld      hl,s_wrnd
        cp      PH_GAMEOVER
        jr      nz,rd3a
        ld      hl,s_wgame
rd3a:   push    hl
        ld      a,ST_HI
        call    tx_style
        ld      d,2
        ld      e,0
        call    txt_begin
        ld      hl,sbuf
        ld      b,8
        call    tx_n
        pop     hl
        call    tx_str
        ld      a,' '
        call    tx_put
        call    txt_end
rd4:    ld      a,ST_LABEL
        call    tx_style
        ld      d,4
        ld      e,0
        ld      hl,s_rhead
        ld      b,32
        call    txt_atn
        xor     a
        ld      (shrow),a
rd5:    ld      a,(shrow)               ; each seat that is not empty
        call    seat_v
        ld      de,sbuf
        ld      b,SEAT_SIZE
rd6:    call    vget
        ld      (de),a
        inc     de
        inc     hl
        djnz    rd6
        ld      a,(shrow)
        add     a,5
        ld      d,a
        ld      e,0
        ld      a,(sbuf+P_KIND)
        or      a
        jr      nz,rd7
        ld      a,ST_NORM
        call    tx_style
        ld      hl,s_blank32
        ld      b,32
        call    txt_atn
        jp      rd9
rd7:    ld      hl,ST_V+OFF_MY_SEAT     ; ours: marked
        call    vget
        ld      hl,shrow
        cp      (hl)
        ld      a,ST_NORM
        jr      nz,rd7a
        ld      a,ST_HI
rd7a:   call    tx_style
        ld      a,(sbuf+P_SCORE)        ; the score (u16)
        ld      (n32),a
        ld      a,(sbuf+P_SCORE+1)
        ld      (n32+1),a
        xor     a
        ld      (n32+2),a
        ld      (n32+3),a
        call    dec32
        ld      a,(shrow)
        add     a,5
        ld      d,a
        ld      e,0
        push    bc
        call    txt_begin
        pop     bc
        ld      a,(shrow)
        ld      hl,myseat
        cp      (hl)
        ld      a,' '
        jr      nz,rd7b
        ld      a,'>'
rd7b:   call    tx_put
        ld      hl,sbuf
        push    bc
        ld      b,8
        call    tx_n
        ld      a,' '
        call    tx_put
        ld      a,(sbuf+P_KIND)
        cp      KIND_BOT
        ld      hl,s_bot3
        jr      z,rd7c
        ld      hl,s_hum
rd7c:   ld      b,4
        call    tx_n
        ld      a,(sbuf+P_WINS)
        call    tx_num
        ld      a,' '
        call    tx_put
        ld      a,' '
        call    tx_put
        pop     bc
        ld      c,8
        call    tx_dec
        ld      a,' '
        call    tx_put
        call    txt_end
rd9:    ld      hl,shrow
        inc     (hl)
        ld      a,(hl)
        cp      SEATS
        jp      nz,rd5
        ret

s_shhead: defb  " ITEM            PRICE PK   OWN", 0
s_shkeys: defb  "FIRE BUYS    LEFT SELLS", 0
s_shop: defb    "SHOP  ROUND ", 0
s_stime: defb   "TIME ", 0
s_cash: defb    "CASH $", 0
s_blank32: defb 0
s_broke: defb   "NOT ENOUGH CASH", 0
s_choose: defb  "# WHEN YOU ARE DONE", 0
s_sdone: defb   "DONE: WAITING FOR THE OTHERS", 0
s_spect: defb   "WATCHING", 0
s_rover: defb   "ROUND OVER", 0
s_gover: defb   "GAME OVER", 0
s_nowin: defb   "NO WINNER", 0
s_wrnd: defb    " WINS THE ROUND", 0
s_wgame: defb   " WINS THE GAME!", 0
s_rhead: defb   " NAME          WINS     SCORE", 0
s_bot3: defb    "BOT", 0
s_hum:  defb    0

; itname: A = an item, DE = where: its name (12 characters at most), DE past it (no NUL)
itname: push    de
        call    ci_rec
        pop     de
        ld      bc,6
        add     hl,bc
        ld      a,(hl)
        inc     hl
        ld      h,(hl)
        ld      l,a
        ld      b,12
itn1:   ld      a,(hl)
        or      a
        ret     z
        ld      (de),a
        inc     de
        inc     hl
        djnz    itn1
        ret

        include "cat.inc"

        SECTION code_user
