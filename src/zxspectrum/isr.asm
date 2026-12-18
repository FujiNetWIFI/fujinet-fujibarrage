; isr.asm -- the ZX Spectrum's frame interrupt, with the NIRVANA+ engine
; (gen/zxspectrum/nirvana.asm, zx.h) or without it.
;
; IM 2: the engine's table at FE00h sends every interrupt to FDFDh, a JP
; whose address (FDFEh) is the engine's (nv_on) or plain_isr's (nv_off).
;
; With the engine on, each frame it draws six of its eight sprites in the top
; border (all at line 0, unused: their time is fixed) and gives the last two's
; time to the sound (slot.asm's nv_slot), then races the beam through
; rows 1-20, giving each 8x2 block its two colours from its table (render.asm
; writes them), then calls its hook, ours (isr_frame). From then until the
; next interrupt (~17.9K T-states on a 48K) the beam is in the HUD rows and
; the bottom border: all the time the program gets, and what it draws in rows
; 0-20 then can't tear.
;
; With it off, plain_isr runs the same hook at once: the whole frame is the
; program's, and every row shows its plain attributes at 5800h. A field loads
; so, its attributes black, and opens with the engine on.
;
; The program never turns interrupts off: a DI over the interrupt's pulse
; would lose the engine a frame. A switch of the vector waits for a frame's
; tick first (HALT), so its two writes land far from the next interrupt.
;
; zsdcc's calls: arguments pushed right to left, a byte as one byte; the
; result in L; IX and IY kept.

        SECTION code_user

        PUBLIC  _nv_start, _nv_on, _nv_off, _nv_tile, _nv_paint
        PUBLIC  _zx_frames, _zx_tick, _zx_engine
        EXTERN  main_engine, delay_128k, _NIRVANAP_ISR_HOOK, _NIRVANAP_TILE_IMAGES
        EXTERN  asm_NIRVANAP_paintC
        EXTERN  _zx_frame_hook, kb_frame, _nv_slot
        EXTERN  race_raster, deltas
IFDEF ZX_STATS
        EXTERN  _zs_ph, _zs_hist, _zs_full, _fld_nd
ENDIF
        PUBLIC  _race_raster, _deltas

; (the engine's attribute table and column offsets, under C's names)
        defc    _race_raster = race_raster
        defc    _deltas = deltas

        defc    VECTOR = $FDFE          ; the JP's address at FDFDh
        defc    NV_DELAY = 57           ; the 128K's delay passes (options 0)

; void nv_start(uint8_t timing) __z88dk_fastcall: the interrupt set up, the
; engine off; its timing a 48K's (L 1), a 128K's or +2's (L 0), or a +2A's or
; +3's (L 2+n: the 128K's delay n passes longer). (The engine's own start
; reads 48K or 128K from byte 004Ch of the ROM paged in; the card says which.)
_nv_start:
        di
        ld      a,l
        cp      2
        jr      c,ns_old
        sub     2
        add     a,NV_DELAY      ; the 128K's passes, and n more
        ld      (delay_128k+1),a
        xor     a
        jr      ns_128
ns_old: or      a
        jr      z,ns_128
        ld      a,2             ; jr over the 128K's delay
ns_128: ld      (delay_128k-1),a
        ld      a,$CD           ; the hook: call isr_frame
        ld      (_NIRVANAP_ISR_HOOK),a
        ld      hl,isr_frame
        ld      (_NIRVANAP_ISR_HOOK+1),hl
        xor     a
        ld      (_zx_engine),a
        ld      a,$FE
        ld      i,a
        im      2
        ld      hl,plain_isr
        ld      (VECTOR),hl
        ei
        ret

; void nv_on(void): the engine from the next frame
_nv_on:
        ld      hl,main_engine
        ld      a,1
        jr      nv_set

; void nv_off(void): the plain interrupt from the next frame (rows 1-20 then
; show 5800h's attributes: the caller sets them)
_nv_off:
        ld      hl,plain_isr
        xor     a
nv_set: halt                    ; (a frame's start: the next interrupt is far)
        ld      (VECTOR),hl
        ld      (_zx_engine),a
        ret

; the engine's hook: every register may change (it restores them all)
isr_frame:
IFDEF ZX_STATS
        ld      a,(_zs_ph)      ; (stats.asm: where the frame's end found the program)
        add     a,a
        ld      e,a
        ld      d,0
        ld      hl,_zs_hist
        add     hl,de
        inc     (hl)
        jr      nz,if_h
        inc     hl
        inc     (hl)
if_h:   ld      hl,(_fld_nd)
        ld      a,h
        or      l
        jr      z,if_e
        ld      hl,(_zs_full)
        inc     hl
        ld      (_zs_full),hl
if_e:
ENDIF
        ld      hl,_zx_frames
        inc     (hl)
        ld      a,1
        ld      (_zx_tick),a
        call    kb_frame                ; (keys.asm: the keys, every frame)
        jp      _zx_frame_hook

; the interrupt without the engine
plain_isr:
        push    af
        push    bc
        push    de
        push    hl
        ex      af,af'
        exx
        push    af
        push    bc
        push    de
        push    hl
        push    ix
        push    iy
        call    _nv_slot                ; (the sound's writes, as the engine's top border makes them)
        call    isr_frame
        pop     iy
        pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        exx
        ex      af,af'
        pop     hl
        pop     de
        pop     bc
        pop     af
        ei
        reti

; void nv_tile(uint8_t tile, uint8_t row, uint8_t col): a 16x16 tile from the
; engine's table at character row, column (row 1-19, col 0-30). Its bitmap is a
; line at a time (2 bytes), then the first column's eight 2-line attributes,
; then the second's. (The engine test's; the field draws its own blocks.)
_nv_tile:
        ld      hl,2
        add     hl,sp
        ld      a,(hl)          ; the tile
        inc     hl
        ld      d,(hl)          ; row
        inc     hl
        ld      e,(hl)          ; column
        ld      l,a
        ld      h,0
        ld      b,h
        ld      c,l
        add     hl,hl
        add     hl,bc           ; x3
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl           ; x48
        ld      bc,(_NIRVANAP_TILE_IMAGES)
        add     hl,bc           ; HL: the tile
        push    de
        push    hl
        call    cell2           ; the top two cells
        pop     hl
        pop     de
        push    de
        push    hl
        ld      bc,16
        add     hl,bc
        inc     d
        call    cell2           ; the bottom two
        pop     hl
        pop     de
        ; the attributes: column 0 top, bottom; column 1 top, bottom
        ld      bc,32
        add     hl,bc
        ld      b,h
        ld      c,l
        call    paint1          ; (d row, e column, bc the 4)
        inc     d
        call    paint1
        dec     d
        inc     e
        call    paint1
        inc     d
paint1: push    bc
        push    de
        ld      a,d
        add     a,a
        add     a,a
        add     a,a
        add     a,8
        ld      d,a             ; the cell's first line, the engine's way
        call    asm_NIRVANAP_paintC
        pop     de
        pop     bc
        ld      hl,4
        add     hl,bc
        ld      b,h
        ld      c,l
        ret

; cell2: the 8 lines of two cells side by side from HL (2 bytes a line), at
; character row D, column E
cell2:  ld      a,d
        and     $18
        or      $40
        ld      b,a             ; the third
        ld      a,d
        and     7
        rrca
        rrca
        rrca
        or      e
        ld      c,a             ; BC: the first line's address
        ld      a,8
c2_l:   ex      af,af'
        ld      a,(hl)
        ld      (bc),a
        inc     hl
        inc     c
        ld      a,(hl)
        ld      (bc),a
        inc     hl
        dec     c
        inc     b
        ex      af,af'
        dec     a
        jr      nz,c2_l
        ret

; void nv_paint(const uint8_t *attrs, uint8_t lin, uint8_t col): a cell's 4
; attributes (lin the engine's: the screen's line + 8)
_nv_paint:
        ld      hl,2
        add     hl,sp
        ld      c,(hl)
        inc     hl
        ld      b,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      e,(hl)
        jp      asm_NIRVANAP_paintC

        SECTION bss_user

_zx_frames:     defs    1
_zx_tick:       defs    1
_zx_engine:     defs    1               ; the engine is on
