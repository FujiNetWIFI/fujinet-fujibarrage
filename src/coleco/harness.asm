; harness.asm -- the Adam's Z80 shot player (src/z80: ply, trk, ops) on the
; ColecoVision's VRAM field (vfld.asm), measuring a recorded shot: exactness
; against refview's picture and the lag. The player's tables, the script
; buffer and the fixture live in the Super Game Module's RAM (COLRUN_SGM=1): this
; harness measures the codec's SPEED; whether the tables fit the stock 1K is the
; RAM ledger's question. No interrupt: colrun writes the frame count at `vbi`
; (a program that counts frames from an NMI would need the VDP lock first).
; The scenario (tools/coleco/harness.sh) loads fix.bin at fix_ram, serves
; segK.bin into _script/_seg_len when `hook` is 80h|k, and starts at hook = 5Ah.
        SECTION code_user
        org     $8000
        defb    $55, $AA
        defw    0, 0, 0, 0
        defw    start
        defs    $21 - $0C, 0
        jp      nmi
start:  di
        ld      sp,$7FF0
        ld      a,1
        out     ($53),a                 ; the SGM's RAM, 2000h-7FFFh
        call    vdp_init
        ld      a,$C3                   ; ready: the scenario loads the fixture
        ld      (hook+1),a
        xor     a
        ld      (hook),a
wgo:    ld      a,(hook)
        cp      $5A
        jr      nz,wgo
        xor     a
        ld      (hook),a
        ld      a,(fix_ram+1)
        ld      b,a
        ld      a,(fix_ram)
        call    fld_setup
        call    fld_clear
        ld      hl,fix_ram+43           ; ground(): the 256 columns, 128 at a time
        ld      (fent),hl
        ld      hl,0
        ld      (fx),hl
        ld      a,128
        ld      (fncols),a
        call    fld_cols
        ld      a,128
        ld      (fncols),a
        call    fld_cols
        ld      a,$C0                   ; the display on
        out     ($BF),a
        ld      a,$81
        out     ($BF),a
        ld      hl,0
        ld      (played),hl
        xor     a
        ld      (seg_no),a
sg_lp:  ld      a,(seg_no)
        or      $80
        ld      (hook),a
sg_w:   ld      a,(hook)
        or      a
        jr      nz,sg_w                 ; served
        ld      hl,(vbi)
        push    hl
        IFDEF   SCRIPT_VRAM
        call    seg_to_vram
        ENDIF
        call    play_segment
        ld      de,(vbi)
        pop     hl
        ex      de,hl
        or      a
        sbc     hl,de                   ; frames this segment took
        ld      de,(played)
        add     hl,de
        ld      (played),hl
        ld      a,(seg_no)
        inc     a
        ld      (seg_no),a
        ld      hl,fix_ram+2
        cp      (hl)
        jr      nz,sg_lp
        ld      b,16                    ; script_end: the heads and beams off
        ld      c,0
se_l:   push    bc
        ld      a,c
        call    trk_stop
        pop     bc
        inc     c
        djnz    se_l
        call    _ops_beams_off
        call    fire_rows_clear
        ld      a,$DD
        ld      (hook),a
        halt

        IFDEF   SCRIPT_VRAM
; the script in VRAM (as the client): the served segment (in _script, RAM) is copied to SCRIPT_V
; before it plays, and the player reads it there
seg_to_vram:
        ld      hl,SCRIPT_V
        ld      a,l
        out     ($BF),a
        ld      a,h
        or      $40
        out     ($BF),a
        ld      hl,_script
        ld      bc,(_seg_len)
stv1:   ld      a,b
        or      c
        ret     z
        ld      a,(hl)
        out     ($BE),a
        inc     hl
        dec     bc
        call    vd
        jr      stv1
vget:   ld      a,l
        out     ($BF),a
        ld      a,h
        out     ($BF),a
        call    vd
        in      a,($BE)
        jp      vd
opcopy: ld      a,l
        out     ($BF),a
        ld      a,h
        out     ($BF),a
        call    vd
op1:    in      a,($BE)
        ld      (de),a
        inc     de
        call    vd
        djnz    op1
        ret
op2v:   ld      de,opbuf
        or      a
        sbc     hl,de
        ld      de,(opbase)
        add     hl,de
        ld      de,SCRIPT_V
        add     hl,de
        ret
        defc    opbuf = $7F40           ; 24 bytes
        defc    opbase = $7F60
        ENDIF

; play_segment: play.c's loop: step as many frames as went by (8 at most), draw, until done
play_segment:
        ld      a,(seg_no)
        or      a
        jr      nz,ps_r
        call    _ply_reset
ps_r:   ld      hl,0
        ld      (_ply_pc),hl
        xor     a
        ld      (_ply_done),a
        ld      a,(vbi)
        ld      (last),a
ps_lp:  ld      a,(vbi)
        ld      hl,last
        sub     (hl)
        jr      z,ps_lp
        cp      9
        jr      c,ps_c
        ld      a,8
ps_c:   ld      b,a
        add     a,(hl)
        ld      (hl),a
ps_st:  push    bc
        call    _ply_step
        pop     bc
        ld      a,(_ply_done)
        or      a
        jr      nz,ps_dn
        djnz    ps_st
ps_dn:  call    _ply_draw
        ld      a,(_ply_done)
        or      a
        jr      z,ps_lp
        jp      _ply_end

nmi:    retn

        INCLUDE "vinit.asm"
        INCLUDE "vfld.asm"

; ---- the player's C-side hooks, stubbed ----------------------------------------
; _c_op: the op byte is at (sp+2) (the caller pushed it); the arguments' length
; is added to _ply_pc (play.c's c_op): the ops only change tanks, the HUD and sound
_c_op:  ld      hl,2
        add     hl,sp
        ld      a,(hl)
        cp      $30
        jr      z,co_talk
        sub     $31
        ld      e,a
        ld      d,0
        ld      hl,co_len
        add     hl,de
        ld      e,(hl)
        jr      co_adv
co_talk:
        ld      hl,(_ply_pc)            ; seat, n, n text bytes
        inc     hl
        ld      de,_script
        add     hl,de
        ld      a,(hl)
        add     a,2
        ld      e,a
        ld      d,0
        jr      co_ad2
co_adv: ld      d,0
co_ad2: ld      hl,(_ply_pc)
        add     hl,de
        ld      (_ply_pc),hl
        ret
co_len: defb    2, 3, 3, 6, 2, 5, 0, 0, 2, 5   ; 31h-3Ah (FLASH: seat byte + level)
_c_anim:
_field_fire:
pt_clear:
        ret
pt_step:
        xor     a
        ret

; the field layer's C names
_fld_plot:
        jp      fld_plot
_fld_swap:
        jp      fld_swap
_fld_get:
        call    fld_get
        ld      l,a
        ret
_fld_ellipse:
        jp      fld_ellipse
_fld_cols:
        jp      fld_cols

        PUBLIC  _fld_plot, _fld_swap, _fld_get, _fld_ellipse, _fld_cols
        IFDEF   SCRIPT_VRAM
        PUBLIC  opbuf, opbase, opcopy, op2v, vget
        ENDIF
        PUBLIC  _script, _seg_len, _st, _shake_n, _c_op, _c_anim, _field_fire, pt_step, pt_clear
        PUBLIC  _fx, _fy, _fx1, _fv, _fold, _fent, _ex, _ey, _erx, _ery, _emode, _fld_ncols
        defc    _fx = fx
        defc    _fy = fy
        defc    _fx1 = fx1
        defc    _fv = fv
        defc    _fold = fold
        defc    _fent = fent
        defc    _ex = ex
        defc    _ey = ey
        defc    _erx = erx
        defc    _ery = ery
        defc    _emode = emode
        defc    _fld_ncols = fncols
        defc    hook = $7F00            ; [0] the scenario's command, [1] C3 when ready
        defc    seg_no = $7F02
        defc    last = $7F03
        defc    played = $7F04          ; word: the frames the segments took
        defc    vbi = $7F0A             ; word: colrun writes the frame count here

        SECTION bss_user
        org     $2000
_script:        defs    1536
_seg_len:       defs    2
_st:            defs    16
_shake_n:       defs    1
fix_ram:        defs    2048
        EXTERN  _ply_reset, _ply_step, _ply_draw, _ply_end, _ply_pc, _ply_done
        EXTERN  trk_stop, _ops_beams_off
