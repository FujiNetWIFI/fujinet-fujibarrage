; gfx.asm -- the text screen: Graphics II as a 32 x 24 character map. The name table holds
; character codes; the font (' ' to '_', 64 glyphs) is in each third of the pattern table in
; three sets, one a colour style: codes 20h-5Fh normal (white on dark blue), 60h-9Fh label
; (yellow), A0h-DFh highlight (dark blue on white). A style is the offset added to the
; character's code (txoff). Fixed code. Writes while the display is on keep 8 us between
; accesses (vd).

        defc    ST_NORM = 0
        defc    ST_LABEL = $40
        defc    ST_HI = $80
        defc    COL_NORM = $F4
        defc    COL_LABEL = $B4
        defc    COL_HI = $4F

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

; gfx_init: the registers, the patterns (the font in each style's code range in each
; third), the colours, a blank name table, no sprites. The display stays blank.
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
        ld      hl,$2000                ; colours: the normal style's everywhere
        ld      bc,$1800
        ld      a,COL_NORM
        call    vfill
        ld      d,3                     ; each third
        ld      hl,0
gi_t:   push    de
        push    hl
        ld      e,3                     ; each style's glyph set
        ld      bc,$0100                ; (code 20h * 8 into the third)
        add     hl,bc
gi_s:   push    de
        push    hl
        ld      de,_font8
        ld      bc,512
        call    vwrite
        pop     hl
        ld      de,$0200                ; the next set: 40h codes on
        add     hl,de
        pop     de
        dec     e
        jr      nz,gi_s
        pop     hl
        ld      de,$0800
        add     hl,de
        pop     de
        dec     d
        jr      nz,gi_t
        ld      d,3                     ; the colours of the label and highlight sets
        ld      hl,$2000
gi_c:   push    de
        push    hl
        ld      de,$0300                ; label: codes 60h-9Fh
        add     hl,de
        push    hl
        ld      bc,512
        ld      a,COL_LABEL
        call    vfill
        pop     hl
        ld      de,$0200                ; highlight: codes A0h-DFh
        add     hl,de
        ld      bc,512
        ld      a,COL_HI
        call    vfill
        pop     hl
        ld      de,$0800
        add     hl,de
        pop     de
        dec     d
        jr      nz,gi_c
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

; txt_clear: every cell a space (the VDP locked meanwhile)
txt_clear:
        ld      a,(fieldon)             ; from the field: the text screens' glyphs again
        or      a
        call    nz,text_mode
        call    vlock
        call    vd
        ld      hl,VR_NAME
        ld      bc,768
        ld      a,' '
        call    vfill
        jp      vfree

; txt_begin: D = row, E = column: the VDP's write address there, the VDP locked against
; the NMI until txt_end. tx_put / tx_str / tx_n / tx_hex / tx_num write from there. Nothing
; else may touch the VDP in between (it has one address): read values first.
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

; tx_style: A = ST_NORM, ST_LABEL or ST_HI for what follows
tx_style:
        ld      (txoff),a
        ret

; tx_put: A = a character (lower case shown as upper), in the style
tx_put: cp      $60
        jr      c,tp1
        sub     $20
tp1:    ld      c,a
        ld      a,(txoff)
        add     a,c
        out     (VDPD),a
        jp      vd
; tx_str: the string at HL, to its NUL
tx_str: ld      a,(hl)
        or      a
        ret     z
        call    tx_put
        inc     hl
        jr      tx_str
; tx_n: the string at HL in exactly B cells: cut, or padded with spaces
tx_n:   ld      a,(hl)
        or      a
        jr      z,txn_p
        call    tx_put
        inc     hl
        djnz    tx_n
        ret
txn_p:  ld      a,' '
        call    tx_put
        djnz    txn_p
        ret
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
; tx_num: A (0-99) as two digits, a leading space for a single
tx_num: ld      c,0
tn1:    cp      10
        jr      c,tn2
        sub     10
        inc     c
        jr      tn1
tn2:    push    af
        ld      a,c
        or      a
        jr      nz,tn3
        ld      a,' '
        jr      tn4
tn3:    add     a,'0'
tn4:    call    tx_put
        pop     af
        add     a,'0'
        jp      tx_put

; txt_at: D = row, E = column, HL = a string: it, once, in the current style
txt_at: push    hl
        call    txt_begin
        pop     hl
        call    tx_str
        jp      txt_end
; txt_atn: as txt_at, in exactly B cells (padded)
txt_atn: push   hl
        push    bc
        call    txt_begin
        pop     bc
        pop     hl
        call    tx_n
        jp      txt_end
; txt_ctr: D = row, HL = a string: centred (32 columns)
txt_ctr: push   hl
        ld      b,0
tc1:    ld      a,(hl)
        or      a
        jr      z,tc2
        inc     hl
        inc     b
        jr      tc1
tc2:    ld      a,32
        sub     b
        srl     a
        ld      e,a
        pop     hl
        jr      txt_at
