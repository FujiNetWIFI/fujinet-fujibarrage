; zxboot.asm -- the ZX Spectrum's boot and FAR code (zx.h).
;
; The tape (tools/zx/mktap.py) is a BASIC loader, the program (and the
; NIRVANA+ engine at DC03h, one block), then the FAR pages: code compiled
; to run at 1000h, where the FujiNet card's window shows a page of its RAM in
; slot 1. The program loads each with the ROM's LD-BYTES (zx_load_block: the
; card serves the tape's blocks at once) and copies it into a card RAM page
; (zx_card_put).
;
; A FAR function is reached through a stub (tools/zx/mkfar.py: `call
; far_tramp; defb page; defw NAME_far`): far_tramp keeps the caller's slot 1
; page and whether the window was in, puts the window in with the callee's
; page in slot 1, calls it with the stack as a direct call leaves it, and puts
; both back. Slot 2 shows the lib's mailbox or a page of the field's store
; (zx_slot2: what we last put there; whoever pages the mailbox in says so), so
; FAR code may call the lib, and anything resident. The interrupt never
; touches either slot.
;
; The card: zx_model (what it found) and zx_reset_config (back to CONFIG),
; through its mailbox (fujinet-firmware pico/zxspectrum/firmware/include/
; fuji_mailbox.h), as the lobby and 5 Card Stud do.
;
; The window covers the Spectrum's ROM (0000h-3FFFh): slot 0 is the card's
; ROM, slot 3 its own RAM. Nothing calls the ROM once the boot is done.

        SECTION FARA
        org     $1000
        SECTION FARB
        org     $1000
        SECTION FARC
        org     $1000
        SECTION FARP                    ; (the player, src/z80)
        org     $1000
        SECTION FARD                    ; (a TEST build's test.c)
        org     $1000
        SECTION FARF                    ; (the field: field.asm)
        org     $1000
        SECTION FART                    ; (the title's picture: title.asm, read through slot 2)
        org     $1000
        SECTION FARS                    ; (the effects and the tunes: ay.asm's snd_frame shows them)
        org     $1000
        SECTION NVGAP                   ; (buffers in NIRVANA+'s unused bytes: render.asm, field.asm)
        org     $F72E

        SECTION code_user

        PUBLIC  _zx_load_block, _zx_card_put, _zx_slot1, _zx_map1, far_tramp
        PUBLIC  _zx_model, _zx_reset_config, _zx_slot2

        defc    PORT_PAGE_A = $283B
        defc    PORT_PAGE_B = $293B
        defc    PAGE_MAILBOX = $48
        defc    MB_MODEL = $2420        ; the mailbox's FN_R_MODEL (fuji_mailbox.h)
        defc    MB_CMD_SEQ = $2423      ; FN_R_CMD_SEQ: a card command's sequence, when done
        defc    MB_REGS = $2500         ; the platform registers
        defc    REG_CARD_ARG = $14
        defc    REG_CARD_CMD = $1C
        defc    REG_CARD_SEQ = $1D
        defc    CMD_RESET = 1
        defc    RESET_CONFIG = 1
        defc    PORT_CONTROL = $2A3B
        defc    LD_BYTES = $0556
        defc    FS_DEPTH = 8            ; FAR calls inside FAR calls, at most

; uint8_t zx_load_block(void *to, uint16_t len): the tape's next data block
; (flag FFh), with the ROM in (as at boot): 1 if it loaded. The ROM's
; interrupt runs while it loads, so IY is the system variables' for it.
_zx_load_block:
        ld      hl,2
        add     hl,sp
        ld      c,(hl)
        inc     hl
        ld      b,(hl)          ; to
        inc     hl
        ld      e,(hl)
        inc     hl
        ld      d,(hl)          ; len
        push    ix
        push    iy
        push    bc
        pop     ix
        ld      iy,$5C3A
        ld      a,$FF
        scf
        call    LD_BYTES
        di
        pop     iy
        pop     ix
        ld      l,0
        ret     nc
        inc     l
        ret

; void zx_card_put(uint8_t page, const void *from): 4K into card RAM page
; through slot 1 (the window as it was after)
_zx_card_put:
        ld      hl,2
        add     hl,sp
        ld      a,(hl)          ; page
        inc     hl
        ld      e,(hl)
        inc     hl
        ld      d,(hl)          ; from
        ld      (_zx_slot1),a
        ld      bc,PORT_PAGE_A
        out     (c),a
        ld      bc,PORT_CONTROL
        in      a,(c)
        and     1
        push    af              ; was the window in?
        ld      a,1
        out     (c),a
        ex      de,hl
        ld      de,$1000
        ld      bc,$1000
        ldir
        pop     af
        ld      bc,PORT_CONTROL
        out     (c),a
        ret

; uint16_t zx_map1(uint16_t want) __z88dk_fastcall: page L in slot 1 with the
; window in (H 1) or out (H 0); the result is what was (as it takes it), for
; putting back. A resident routine reading a FAR page's data maps it so, and
; puts back what was before it returns.
_zx_map1:
        ld      a,(_zx_slot1)
        ld      e,a             ; the page that was
        ld      a,l
        ld      (_zx_slot1),a
        ld      bc,PORT_PAGE_A
        out     (c),a
        ld      bc,PORT_CONTROL
        in      a,(c)
        and     1
        ld      d,a             ; the window that was
        ld      a,h
        out     (c),a
        ex      de,hl           ; L the page, H the window that were
        ret

; mb_in: the mailbox in slot 2 (zx_slot2 says so) with the window in; E
; whether the window was in (keeps HL)
mb_in:  ld      a,PAGE_MAILBOX
        ld      (_zx_slot2),a
        ld      bc,PORT_PAGE_B
        out     (c),a
        ld      bc,PORT_CONTROL
        in      a,(c)
        and     1
        ld      e,a
        ld      a,1
        out     (c),a
        ret

; uint8_t zx_model(void): the model the card found (ZX_MODEL_*: 1 a 48K, 2 a
; 128K or +2, 3 a +2A or +3), the window as it was after
_zx_model:
        call    mb_in
        ld      a,(MB_MODEL)
        ld      l,a
        ld      a,e
        out     (c),a
        ret

; void zx_reset_config(void): the card resets the Spectrum into CONFIG (a
; command: its arguments, the command, then a new sequence number); back only
; if the card never answers
_zx_reset_config:
        call    mb_in
        ld      a,(MB_CMD_SEQ)
        inc     a
        ld      d,a
        ld      a,RESET_CONFIG
        ld      (MB_REGS+REG_CARD_ARG),a
        ld      a,CMD_RESET
        ld      (MB_REGS+REG_CARD_CMD),a
        ld      a,d
        ld      (MB_REGS+REG_CARD_SEQ),a
        ld      hl,0
rc_l:   ld      a,(MB_CMD_SEQ)
        cp      d
        jr      z,rc_x
        dec     hl
        ld      a,h
        or      l
        jr      nz,rc_l
rc_x:   ld      a,e
        out     (c),a
        ret

; the stub's call: (SP) -> page, target; under it the caller's return.
; The target's page already in: straight there, the caller's return as it was
; (~90 T-states: nothing to put back). Otherwise the page in (and the window,
; in for good since plat_init), the caller's return and the page that was on
; fs_stack, the target called with its arguments as a direct call leaves
; them, then the page put back and the result (L, HL or DEHL) returned (~470).
far_tramp:
        pop     hl
        ld      a,(hl)          ; the page
        inc     hl
        ld      e,(hl)
        inc     hl
        ld      d,(hl)          ; the target
        ld      hl,_zx_slot1
        cp      (hl)
        jr      nz,ft_sw
        ex      de,hl
        jp      (hl)
ft_sw:  ld      c,a
        ld      a,(hl)
        ld      (ft_was),a      ; the page that was
        ld      (hl),c
        ld      a,c
        ld      bc,PORT_PAGE_A
        out     (c),a
        ld      bc,PORT_CONTROL
        ld      a,1
        out     (c),a
        pop     hl              ; the caller's return
        push    de              ; (the target)
        ex      de,hl
        ld      hl,(fs_ptr)     ; a frame: the return, the page that was
        dec     hl
        ld      (hl),d
        dec     hl
        ld      (hl),e
        dec     hl
        ld      a,(ft_was)
        ld      (hl),a
        ld      (fs_ptr),hl
        pop     hl
        call    ft_jp           ; the target sees its arguments as a direct call leaves them
        push    hl              ; (the result: L, HL or DEHL)
        push    de
        ld      hl,(fs_ptr)
        ld      a,(hl)
        ld      (_zx_slot1),a
        ld      bc,PORT_PAGE_A
        out     (c),a
        inc     hl
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      (fs_ptr),hl
        ld      (ft_ret),de
        pop     de
        pop     hl
        push    hl
        ld      hl,(ft_ret)
        ex      (sp),hl
        ret
ft_jp:  jp      (hl)

        SECTION data_user
fs_ptr:         defw    fs_stack + FS_DEPTH * 4

        SECTION bss_user
_zx_slot1:      defs    1
_zx_slot2:      defs    1               ; the page in slot 2 as we last set it (the store's cache)
ft_ret:         defs    2
ft_was:         defs    1
fs_stack:       defs    FS_DEPTH * 4
