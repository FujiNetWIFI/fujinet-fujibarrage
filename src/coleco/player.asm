; player.asm -- the shot player in the client: the Adam's Z80 player (src/z80: ply, trk, ops, built
; with SCRIPT_VRAM: the script stays in VRAM and the current op is copied out), its hooks into the
; client, and the segment loop. Fixed code. The tables are sized for 1K: 8 blasts, 6 settles, 6 tracks.
;
; The player's C names for the field codec (vfld.asm) and the variables.

; (the tables: build.sh's -D: NBLAST 8, NSETTLE 6, N 6 tracks with SLOTCLAMP, SCRIPT_VRAM)
        PUBLIC  _fld_plot, _fld_swap, _fld_get, _fld_ellipse, _fld_cols
        PUBLIC  _fx, _fy, _fx1, _fv, _fold, _fent, _ex, _ey, _erx, _ery, _emode, _fld_ncols
        PUBLIC  _seg_len, _st, _shake_n, _c_op, _c_anim, _field_fire, pt_step, pt_clear
        PUBLIC  opbuf, opbase, opcopy, op2v, vget
        EXTERN  _ply_reset, _ply_step, _ply_draw, _ply_end, _ply_pc, _ply_done
        EXTERN  trk_stop, _ops_beams_off

; opcopy: B bytes from VRAM HL to RAM DE (the op's bytes: see ply.asm's setp). Keeps nothing.
opcopy: call    vlock
        call    vd
        ld      a,l
        out     (VDPC),a
        ld      a,h
        out     (VDPC),a
        call    vd
op1:    in      a,(VDPD)
        ld      (de),a
        inc     de
        call    vd
        djnz    op1
        jp      vfree

; op2v: HL = an address in opbuf -> the same byte's address in the VRAM script. Clobbers DE.
op2v:   ld      de,opbuf
        or      a
        sbc     hl,de
        ld      de,(opbase)
        add     hl,de
        ld      de,SCRIPT_V
        add     hl,de
        ret

; _c_op: ops 30h-3Ah but wind and shake: the op byte is at (sp+2). Its arguments' length is added to
; _ply_pc. M3a: the lengths only (the tanks, the balloons, the sound and the damage come next).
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
        ld      hl,(_ply_pc)            ; seat, n, n text bytes: n is at script[pc + 1]
        inc     hl
        ld      de,SCRIPT_V
        add     hl,de
        call    vget
        add     a,2
        ld      e,a
        ld      d,0
        jr      co_ad2
co_adv: ld      d,0
co_ad2: ld      hl,(_ply_pc)
        add     hl,de
        ld      (_ply_pc),hl
        ret
co_len: defb    2, 3, 3, 6, 2, 5, 0, 0, 2, 5   ; 31h-3Ah (FLASH: a seat byte and the level)
_c_anim:
_field_fire:
pt_clear:
        ret
pt_step:
        xor     a
        ret

; the field codec's C names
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
        defc    _seg_len = seglen
        defc    _st = wind_ram - OFF_WIND       ; (only the wind is written, by o_wind)

; play_seg: a segment is whole (segrdy): play it as src/play.c's play_segment does: the frames that
; went by (dt, 8 at most) of steps, then the picture's draw, till OP_END; its end (settles land);
; the script's end after the last; then our D is owed.
play_seg:
        ld      a,1
        ld      (inscr),a
        ld      a,(segno)
        or      a
        call    z,_ply_reset
        ld      hl,0
        ld      (_ply_pc),hl
        xor     a
        ld      (_ply_done),a
ps_lp:  call    frame
        ld      a,(dt)
        ld      b,a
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
        call    _ply_end
        ld      a,(segflg)
        and     S_LAST_SEG
        call    nz,script_end
        jp      ndone

; script_end: after the last segment: the heads and the beams off, no fire left
script_end:
        ld      b,N
        ld      c,0
se_l:   push    bc
        ld      a,c
        call    trk_stop
        pop     bc
        inc     c
        djnz    se_l
        call    _ops_beams_off
        call    fire_rows_clear
        xor     a
        ld      (inscr),a
        ret
