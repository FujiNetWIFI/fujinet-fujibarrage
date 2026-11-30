; barrage.asm -- FujiBarrage for the stock ColecoVision on the FujiNet cartridge.
;
; M1 (done): the image (header, START, the frame interrupt with the VDP's lock, page
; switching), the text screens (title, name, rooms, the waiting room), the mailbox, the
; appkeys and the link (net.asm). A stock console: 1K of RAM at 7000h-73FFh, no OS7 (the
; BIOS boots us; we never call it). The state and the script live in VRAM (ST_V, SCRIPT_V).
;
;   8000h-BFFFh  code_fixed   the header, the core, the link
;   C000h-DFFFh  code_p0..pN  one image page at a time (read FNBKSEL+n)
;   E000h-F7FFh  rodata_user  the font, the tables
;   F800h-FFFFh  the cartridge's mailbox
;
; The image (tools/coleco/mkimage.py) is the 32K window, then pages 1..N.
        INCLUDE "equ.inc"
        EXTERN  _snd_init, _snd_nmi, _snd_cue, _snd_stop, _snd_tune
        PUBLIC  _frame_count
        EXTERN  _t_title1, _t_title2, _t_win1, _t_win2, _t_over1, _t_over2, _t_shop1, _t_shop2

; ---- RAM ----------------------------------------------------------------------
        SECTION bss_user
        org     RAMBASE
frames: defs    2                       ; the frame count (the NMI's)
        defc    _frame_count = frames
lastf:  defs    2
vdpbusy: defs   1                       ; the game is at the VDP: the NMI leaves its status
vdppend: defs   1
curpg:  defs    1                       ; the page at C000h
fca:    defs    1
fchl:   defs    2
fctgt:  defs    2
nseq:   defs    1                       ; the SEQ the last transaction was posted with
        INCLUDE "netvars.inc"
fldvars: defs   $D0                     ; the field codec's (vfld.asm: RAMB)
        defc    RAMB = fldvars
        defc    VDEF = 1                ; (vd, vlock, vfree are ours)

; ---- the fixed code -------------------------------------------------------------
        SECTION code_user
        org     $8000
        defb    $55, $AA                ; (no title screen)
        defw    0, 0, 0, 0              ; sprite names, order, the WP buffer, the controllers
        defw    start
        jp      rstret                  ; RST 08h-38h
        jp      rstret
        jp      rstret
        jp      rstret
        jp      rstret
        jp      rstret
        jp      rstret
        jp      nmi                     ; 8021h: the BIOS's NMI (0066h) jumps here
rstret: ret

; nmi: the VDP's frame interrupt. Reading the status acknowledges it but resets the
; VDP's address latch, which would spoil an address being set or a burst under way:
; while the game is at the VDP (vdpbusy) the status is left and vdppend set (the VDP
; holds its interrupt line down, so no other NMI comes); vfree catches up. It must
; never read F800h or above.
nmi:    push    af
        ld      a,(vdpbusy)
        or      a
        jr      nz,nmidef
        call    nmisave
        pop     af
        retn
nmidef: ld      a,1
        ld      (vdppend),a
        pop     af
        retn

nmisave:
        push    bc
        push    de
        push    hl
        push    ix
        push    iy
        ex      af,af'
        push    af
        exx
        push    bc
        push    de
        push    hl
        call    nmiwork
        pop     hl
        pop     de
        pop     bc
        exx
        pop     af
        ex      af,af'
        pop     iy
        pop     ix
        pop     hl
        pop     de
        pop     bc
        ret

; nmiwork: one frame: the status (acknowledged) and the clock.
nmiwork:
        in      a,(VDPC)
        ld      hl,(frames)
        inc     hl
        ld      (frames),hl
        jp      _snd_nmi                ; the sound's frame (src/sound/snd.asm)

; vlock / vfree: around every VDP address and data burst once the interrupt is on.
; Both keep every register.
vlock:  push    af
        ld      a,1
        ld      (vdpbusy),a
        pop     af
        ret
vfree:  push    af
vfr0:   xor     a
        ld      (vdpbusy),a
        ld      a,(vdppend)
        or      a
        jr      nz,vfr1
        pop     af
        ret
vfr1:   ld      a,1                     ; a frame came meanwhile: take it now, with the
        ld      (vdpbusy),a             ; next one kept out until it is done
        xor     a
        ld      (vdppend),a
        call    nmisave
        jr      vfr0

; vd: a 27 T pause (the call and return) between two VDP accesses: 8 us.
vd:     ret

; ---- start-up ------------------------------------------------------------------
; start: power-on or RESET. RESET restarts here but never resets the cart: the
; page, the socket and ACKSEQ are as they were.
start:  di
        ld      sp,STACK
        ld      a,1                     ; first: the NMI waits until we are set up
        ld      (vdpbusy),a
        ld      a,(FNBKSEL+0)           ; page 0 (RESET leaves the page as it was)
        xor     a
        ld      (curpg),a
        ld      hl,RAMBASE              ; our variables: zero
        ld      de,RAMBASE+1
        ld      bc,STKLOW-RAMBASE-1
        ld      (hl),0
        ldir
        ld      a,K_NONE
        ld      (kraw),a
        ld      a,1
        ld      (vdpbusy),a
        call    gfx_init                ; the screen, blank
        xor     a
        ld      (vdpbusy),a
        call    _snd_init               ; the sound quiet and on
        call    gfx_show                ; the frame interrupt on
        ld      b,120                   ; the cart: 'F', 'N', a protocol (it may take a
st2:    push    bc                      ; moment to paint its mailbox)
        ld      a,(FNMAGF)
        cp      'F'
        jr      nz,st3
        ld      a,(FNMAGN)
        cp      'N'
        jr      nz,st3
        ld      a,(FNPVER)
        cp      1                       ; (the Coleco's: 1 serves flat and APPBANK images)
        jr      c,st3
        pop     bc
        jp      main
st3:    call    wait1
        pop     bc
        djnz    st2
        ld      de,10*256+8             ; no FujiNet cart: say so, stop
        call    txt_begin
        ld      hl,s_needs
        call    tx_str
        call    txt_end
sthalt: halt
        jr      sthalt
s_needs: defb   "NEEDS A FUJINET CART", 0

; ---- paging ---------------------------------------------------------------------
; selpg: map page A at C000h. Preserves BC, DE, HL.
selpg:  and     $7F
        ld      (curpg),a
        push    hl
        add     a,FNBKLO
        ld      l,a
        ld      h,FNRSELP
        ld      a,(hl)
        pop     hl
        ret

; farcall: call into a page; the page and address follow the CALL:
;       call    farcall
;       defb    page
;       defw    routine
; A, BC, DE, HL go in and come back as the routine left them (and F). The caller's
; page is mapped again on return, so a page may call another this way.
farcall:
        ld      (fca),a
        ld      (fchl),hl
        pop     hl
        ld      a,(hl)                  ; page
        inc     hl
        push    de
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      (fctgt),de
        pop     de
        push    hl                      ; the real return
        ld      h,a
        ld      a,(curpg)
        push    af                      ; the caller's page
        ld      a,h
        call    selpg
        ld      hl,(fchl)
        ld      a,(fca)
        call    fcjmp
        ld      (fchl),hl
        pop     hl                      ; H = the caller's page
        push    af
        ld      a,h
        call    selpg
        pop     af
        ld      hl,(fchl)
        ret
fcjmp:  push    hl
        ld      hl,(fctgt)
        ex      (sp),hl
        ret

        INCLUDE "fujilib.inc"
        INCLUDE "gfx.asm"
        INCLUDE "input.asm"
        INCLUDE "ui.asm"
        INCLUDE "shop.asm"
        INCLUDE "net.asm"
        INCLUDE "boot.asm"
        INCLUDE "vfld.asm"
        INCLUDE "field.asm"
        INCLUDE "aim.asm"
        INCLUDE "items.asm"
        INCLUDE "player.asm"
        INCLUDE "main.asm"

; (pages: C000h-DFFFh, code_p0 the window's own, code_p1.. image pages 1..N, each its own
; section at org C000h: none yet. The skeleton's page-switch test passed in M1: farcall
; works over APPBANK, and mkimage lays out whatever sections exist.)

; ---- the font and tables (E000h-F7FFh) ------------------------------------------------
        SECTION rodata_user
        org     $E000
        INCLUDE "font.asm"
        INCLUDE "tanks.asm"

