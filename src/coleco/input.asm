; input.asm -- controller 1 read straight from the ports (no OS7): strobe the stick (out C0h),
; read FCh (directions, the left fire, active low), strobe the keypad (out 80h), read FCh
; (the key's wire code in the low nibble, the right fire). Fixed code.
;
;   indir    directions held (D_*), prvdir last frame's
;   inbtn    a fire button held; evbtn it went down this frame
;   evkey    a key that went down this frame (0-9, K_CLR '*', K_ENT '#', K_NONE)
        defc    D_UP = 1
        defc    D_DOWN = 2
        defc    D_LEFT = 4
        defc    D_RIGHT = 8
        defc    K_NONE = $FF
        defc    K_CLR = 10              ; '*'
        defc    K_ENT = 11              ; '#'

; inpoll: once a frame. Clobbers A, BC, DE, HL.
inpoll: ld      a,(indir)
        ld      (prvdir),a
        out     ($C0),a                 ; the stick: directions and the left fire
        nop
        nop
        nop
        nop
        nop
        nop
        in      a,($FC)
        cpl                             ; (active low): 1 = pressed
        ld      c,a
        xor     a
        bit     0,c                     ; up
        jr      z,ip1
        or      D_UP
ip1:    bit     1,c                     ; right
        jr      z,ip2
        or      D_RIGHT
ip2:    bit     2,c                     ; down
        jr      z,ip3
        or      D_DOWN
ip3:    bit     3,c                     ; left
        jr      z,ip4
        or      D_LEFT
ip4:    ld      (indir),a
        ld      a,c
        and     $40                     ; the left fire
        ld      b,a
        out     ($80),a                 ; the keypad: its code and the right fire
        nop
        nop
        nop
        nop
        nop
        nop
        in      a,($FC)
        ld      d,a
        cpl
        and     $40
        or      b                       ; B: either fire (bit 6)
        ld      b,a
        ld      a,d
        and     $0F                     ; the key's wire code -> its key
        ld      e,a
        ld      hl,kp_codes
        ld      c,0
ip5:    ld      a,(hl)
        cp      e
        jr      z,ip6
        inc     hl
        inc     c
        ld      a,c
        cp      12
        jr      nz,ip5
        ld      c,K_NONE
ip6:    ld      a,(kraw)                ; the same key as last frame: no event
        ld      d,a
        ld      a,c
        ld      (kraw),a
        cp      d
        jr      nz,ip7
        ld      c,K_NONE
ip7:    ld      a,c
        ld      (evkey),a
        ld      a,b                     ; the fire's level
        or      a
        jr      z,ip8
        ld      a,1
ip8:    ld      b,a
        ld      hl,inbtn
        ld      a,(hl)
        ld      (hl),b
        xor     1                       ; it was up, is down: an event
        and     b
        ld      (evbtn),a
        ret

kp_codes: defb  $0A, $0D, $07, $0C, $02, $03, $0E, $05, $01, $0B, $09, $06
