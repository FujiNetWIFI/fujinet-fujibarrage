; gfx.asm -- the text screen: Graphics II as a 32 x 24 character map, one colour for
; everything for now (the name table holds ASCII, the font is in all three thirds).
; Fixed code. Writes while the display is on keep 8 us between accesses (vd).

        defc    TXT_COL = $F4           ; white on dark blue

; vregs: R0 Graphics II, R1 16K blank, R2 name 1800h, R3 colour 2000h, R4 patterns 0,
; R5 SAT 1B00h, R6 sprite patterns 1800h (indexed from 112: clear of the name table), R7 backdrop
vregs:  defb    $02, $80, $06, $FF, $03, $36, $03, $04

; vfill: HL = VRAM address, BC = count, A = value (the display blank, or slow enough)
vfill:  ld      e,a
        ld      a,l
        out     (VDPC),a
        ld      a,h
        or      $40
        out     (VDPC),a
vf1:    ld      a,e
        out     (VDPD),a
        dec     bc
        ld      a,b
        or      c
        jr      nz,vf1
        ret

; vwrite: HL = VRAM address, DE = source, BC = count
vwrite: ld      a,l
        out     (VDPC),a
        ld      a,h
        or      $40
        out     (VDPC),a
vw1:    ld      a,(de)
        out     (VDPD),a
        inc     de
        dec     bc
        ld      a,b
        or      c
        jr      nz,vw1
        ret

; gfx_init: the registers, the patterns (the font in each third), every colour, a
; blank name table, no sprites. The display stays blank.
gfx_init:
        ld      hl,vregs
        ld      b,8
        ld      c,0
gi_r:   ld      a,(hl)
        out     (VDPC),a
        ld      a,c
        or      $80
        out     (VDPC),a
        inc     hl
        inc     c
        call    vd
        djnz    gi_r
        ld      hl,0                    ; patterns: all blank
        ld      bc,$1800
        xor     a
        call    vfill
        ld      hl,$0100                ; the font (' ' to '_', code 20h up) in each third
        ld      b,3
gi_f:   push    bc
        push    hl
        ld      de,_font8
        ld      bc,512
        call    vwrite
        pop     hl
        ld      de,$0800
        add     hl,de
        pop     bc
        djnz    gi_f
        ld      hl,$2000                ; colours
        ld      bc,$1800
        ld      a,TXT_COL
        call    vfill
        ld      hl,VR_NAME              ; the name table: spaces
        ld      bc,768
        ld      a,' '
        call    vfill
        ld      hl,VR_SAT               ; no sprites
        ld      bc,1
        ld      a,$D0
        jp      vfill

; gfx_show / gfx_begin: the display on with the frame interrupt / blank
gfx_show:
        ld      a,$E0
        out     (VDPC),a
        ld      a,$81
        out     (VDPC),a
        ret
gfx_begin:
        ld      a,$80
        out     (VDPC),a
        ld      a,$81
        out     (VDPC),a
        ret

; txt_begin: D = row, E = column: the VDP's write address there, the VDP locked
; against the NMI until txt_end. tx_put / tx_str / tx_hex write from there.
txt_begin:
        ld      l,d
        ld      h,0
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      d,0
        add     hl,de
        ld      de,VR_NAME
        add     hl,de
        call    vlock
        call    vd
        ld      a,l
        out     (VDPC),a
        ld      a,h
        or      $40
        out     (VDPC),a
        ret
txt_end:
        jp      vfree

; tx_put: A = a character (lower case shown as upper)
tx_put: cp      $60
        jr      c,tp1
        sub     $20
tp1:    out     (VDPD),a
        jp      vd
; tx_str: the string at HL, to its NUL
tx_str: ld      a,(hl)
        or      a
        ret     z
        call    tx_put
        inc     hl
        jr      tx_str
; tx_hex: A as two hex digits
tx_hex: push    af
        rrca
        rrca
        rrca
        rrca
        call    tx_nib
        pop     af
tx_nib: and     $0F
        add     a,'0'
        cp      ':'
        jr      c,tx_put
        add     a,7
        jr      tx_put
