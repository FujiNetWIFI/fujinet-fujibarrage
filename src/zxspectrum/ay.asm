; ay.asm -- the sound's back end on the ZX Spectrum (src/sound/snd.asm's three
; voices: sn_update, sn_quiet, as src/sn76489/sn.asm is the Adam's), and its
; frame (snd_frame, from the frame interrupt).
;
; With an AY-3-8912 (every 128K, +2, +2A, +3, or a 48K's interface at FFFDh
; and BFFDh: found at start-up by reading a register back), each voice is a
; channel, A on A, B on B, C on C: a tone its period (the core's unit is the
; AY's own; gen/zxspectrum/sound.asm's tunes are pitched for the 128's 1.7734
; MHz clock), a noise its period in register 6 (one noise for all: A's, else
; C's, else B's) and the mixer's noise bit; the volume as it is.
;
; With none (a bare 48K): the beeper, a burst a frame of the loudest voice.
; The engine's interrupt takes most of each frame, so the beeper can sound
; only in bursts (FujiBlast's way): a tone about 2.5 octaves up (a few
; cycles of it fit), a noise as random toggles. The tunes are the AY's only.
;
; Neither is written here: sn_update leaves registers 0-10 in sl_reg, or
; snd_frame picks the burst (sl_kind, sl_hp, sl_bc), and the next frame's
; top border writes them (src/zxspectrum/slot.asm: time the engine spends
; anyway, so the game's never pays for the chip).
;
; The effects and the tunes (gen/zxspectrum/sound.asm) are a FAR page of the
; card's RAM (D7): snd_frame shows it in slot 1 while the core steps, then
; puts back the page zx_slot1 says (every change of slot 1 sets zx_slot1
; before its port, so an interrupt between the two puts back the new one).

        SECTION code_user

        PUBLIC  sn_update, sn_quiet, _zx_snd_detect, _snd_frame, _zx_ay
        EXTERN  snd_va, snd_vb, snd_vc, _snd_nmi, _zx_slot1, fx_border
        EXTERN  sl_kind, sl_hp, sl_bc, sl_reg

        defc    AY_REG = $FFFD
        defc    AY_DATA = $BFFD
        defc    PORT_PAGE_A = $283B
        defc    SND_PAGE = $D7
        defc    SL_TONE = 1             ; (slot.asm's paths)
        defc    SL_NOISE = 2
        defc    SL_AY = 3

; void snd_frame(void): the frame interrupt's (every register free): the
; core's jiffies with the sound's page in slot 1; then the next frame's
; slot: the AY's registers, or the beeper's burst
_snd_frame:
        ld      a,SND_PAGE
        ld      bc,PORT_PAGE_A
        out     (c),a
        call    _snd_nmi
        ld      a,(_zx_slot1)
        ld      bc,PORT_PAGE_A
        out     (c),a
        ld      a,(_zx_ay)
        or      a
        jp      z,beep
        ld      a,SL_AY
        ld      (sl_kind),a
        ret

; ay: register A = E (keeps D, HL)
ay:     ld      bc,AY_REG
        out     (c),a
        ld      b,AY_DATA / 256
        out     (c),e
        ret

; reg: register A's image = E (keeps BC, D, HL)
reg:    push    hl
        ld      hl,sl_reg
        add     a,l
        ld      l,a
        jr      nc,rg_1
        inc     h
rg_1:   ld      (hl),e
        pop     hl
        ret

; uint8_t zx_snd_detect(void): 1 if there's an AY (register 0 reads back what
; is written, twice); the mixer's I/O bits kept as found
_zx_snd_detect:
        xor     a
        ld      e,$A5
        call    ay
        ld      bc,AY_REG
        in      a,(c)
        cp      $A5
        jr      nz,zd_no
        xor     a
        ld      e,$5A
        call    ay
        ld      bc,AY_REG
        in      a,(c)
        cp      $5A
        jr      nz,zd_no
        ld      a,7
        out     (c),a
        in      a,(c)
        and     $C0
        ld      (ay_io),a
        ld      a,1
        ld      (_zx_ay),a
        call    sn_quiet        ; (the image: silent, the I/O bits as found)
        ld      l,1
        ret
zd_no:  xor     a
        ld      (_zx_ay),a
        ld      l,a
        ret

; sn_quiet: every channel silent, the mixer all off (the image: the next
; frame's slot writes it)
sn_quiet:
        xor     a
        ld      (sl_reg+8),a
        ld      (sl_reg+9),a
        ld      (sl_reg+10),a
        ld      a,(ay_io)
        or      $3F
        ld      (sl_reg+7),a
        ret

; sn_update: the three voices as the AY's registers (on a bare 48K: nothing
; here, beep reads them)
sn_update:
        ld      a,(_zx_ay)
        or      a
        ret     z
        ld      a,$3F           ; the mixer: all off, then each voice's on
        ld      (mix),a
        xor     a
        ld      (nz_set),a
        ld      hl,snd_va       ; (the noise's period: A's, C's, B's)
        ld      d,0
        call    channel
        ld      hl,snd_vc
        ld      d,2
        call    channel
        ld      hl,snd_vb
        ld      d,1
        call    channel
        ld      a,(ay_io)
        ld      e,a
        ld      a,(mix)
        or      e
        ld      (sl_reg+7),a
        ret

; channel: voice HL on channel D (0-2)
channel:
        ld      a,(hl)          ; its kind
        or      a
        jr      z,ch_off
        cp      2
        jr      z,ch_noise
        ; a tone: its period (12 bits), the mixer's tone bit on
        inc     hl
        ld      e,(hl)
        inc     hl
        ld      a,(hl)
        cp      16
        jr      c,ch_t1
        ld      a,15
        ld      e,$FF
ch_t1:  push    af
        ld      a,d
        add     a,a
        call    reg             ; (R 2ch: the low byte)
        pop     af
        ld      e,a
        ld      a,d
        add     a,a
        inc     a
        call    reg             ; (R 2ch + 1)
        inc     hl
        ld      c,(hl)          ; (the volume)
        ld      a,d             ; the tone's bit: 1 << ch
        call    bit_of
        cpl
        ld      hl,mix
        and     (hl)
        ld      (hl),a
        jr      ch_vol
ch_noise:
        inc     hl
        ld      a,(nz_set)      ; the noise's period, once
        or      a
        jr      nz,ch_n1
        inc     a
        ld      (nz_set),a
        ld      a,(hl)
        and     31
        jr      nz,ch_n0
        inc     a
ch_n0:  ld      e,a
        ld      a,6
        call    reg
ch_n1:  inc     hl
        inc     hl
        ld      c,(hl)
        ld      a,d             ; the noise's bit: 8 << ch
        call    bit_of
        add     a,a
        add     a,a
        add     a,a
        cpl
        ld      hl,mix
        and     (hl)
        ld      (hl),a
ch_vol: ld      a,c
        and     15
        ld      e,a
        ld      a,d
        add     a,8
        jp      reg
ch_off: ld      e,0
        ld      a,d
        add     a,8
        jp      reg

; bit_of: A = 1 << A (0-2)
bit_of: or      a
        ld      a,1
        ret     z
        add     a,a
        bit     1,d             ; (D the same: 1 or 2)
        ret     z
        add     a,a
        ret

; ---- the beeper ---------------------------------------------------------------

; beep: the next frame's burst (slot.asm): the loudest voice that sounds
; (volume 9 and up); a tone's half period P/32 passes of 90 T (the note's own
; is P x 15.6 T: ~2.5 octaves up, a few cycles of it in the burst)
beep:   xor     a
        ld      (bp_vol),a
        ld      h,a
        ld      l,a
        ld      (bp_v),hl
        ld      hl,snd_va
        call    loud
        ld      hl,snd_vc
        call    loud
        ld      hl,snd_vb
        call    loud
        ld      a,(fx_border)
        and     7
        ld      (sl_bc),a
        ld      hl,(bp_v)
        ld      a,h
        or      l
        jr      z,bp_set        ; (A 0: nothing)
        ld      a,(hl)          ; the kind
        cp      2
        jr      z,bp_set        ; (SL_NOISE)
        inc     hl
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        ex      de,hl
        ld      b,5
bp_sh:  srl     h
        rr      l
        djnz    bp_sh
        ld      a,h
        or      l
        jr      nz,bp_t1
        inc     l
bp_t1:  ld      (sl_hp),hl
        ld      a,SL_TONE
bp_set: ld      (sl_kind),a
        ret

; loud: voice HL the burst's, if it sounds louder than the one so far
loud:   ld      a,(hl)
        or      a
        ret     z
        push    hl
        inc     hl
        inc     hl
        inc     hl
        ld      a,(hl)          ; its volume
        pop     hl
        cp      9
        ret     c
        ld      e,a
        ld      a,(bp_vol)
        cp      e
        ret     nc
        ld      a,e
        ld      (bp_vol),a
        ld      (bp_v),hl
        ret

        SECTION bss_user
_zx_ay:         defs    1               ; an AY is there
ay_io:          defs    1               ; the mixer's I/O bits, as found
mix:            defs    1
nz_set:         defs    1
bp_v:           defs    2               ; the burst's voice
bp_vol:         defs    1
