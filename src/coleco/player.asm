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

; sndq: A = a cue (the SND_* of a SOUND op, or UI_TICK + n), B = its size: asked of the sound
; engine (snd.asm: C's snd_cue(id, size)). Keeps nothing.
sndq:   push    af
        push    bc
        push    de
        push    hl
        ld      e,a
        ld      d,b
        push    de
        call    _snd_cue
        pop     de
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; sndtune: HL = a tune's first channel, DE = its second: started (snd_tune(ch1, ch2))
sndtune: push   af
        push    bc
        push    de
        push    hl
        push    de
        push    hl
        call    _snd_tune
        pop     hl
        pop     de
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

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

; seat_v: A = a seat (below SEATS) -> HL = its record in the VRAM state
seat_v: ld      e,a
        add     a,a
        add     a,a
        add     a,a
        ld      d,a                     ; 8 s
        add     a,a                     ; 16 s
        add     a,d                     ; 24 s
        add     a,e                     ; 25 s
        ld      l,a
        ld      h,0
        ld      de,ST_V+OFF_SEATS
        add     hl,de
        ret

; _c_op: ops 30h-3Ah but wind and shake: the op byte is at (sp+2); its arguments are in opbuf (the
; op's copy: opbuf[0] the op, opbuf[1] the seat). The tanks, the damage and the flash are written
; into the state's copy in VRAM (the sprites and the HUD are drawn from it by c_fx); TALK, SOUND
; and SHIELD only advance. Then the arguments' length is added to _ply_pc.
_c_op:  ld      hl,2
        add     hl,sp
        ld      a,(hl)
        ld      c,a                     ; C: the op
        ld      a,(opbuf+1)
        ld      b,a                     ; B: the seat (or NONE)
        ld      a,c
        cp      OP_TANK
        jr      z,co_tank
        cp      OP_FALL
        jr      z,co_fall
        cp      OP_DAMAGE
        jr      z,co_dmg
        cp      OP_DEATH
        jr      z,co_death
        cp      OP_FIRE
        jr      z,co_fire
        cp      OP_SOUND
        jr      nz,co_nsd
        ld      a,(opbuf+2)             ; SOUND: the cue (the seat byte) and its size
        ld      b,a
        ld      a,(opbuf+1)
        call    sndq
        jp      co_len
co_nsd: cp      OP_FLASH
        jr      nz,co_len
        ld      a,3                     ; FLASH: the screen white for a few frames
        ld      (flash_n),a
        jr      co_len
co_tank:                                ; TANK: seat, x16, y, angle
        call    co_pos
        ld      a,(opbuf+5)
        ld      e,P_ANGLE
        call    co_put
        jr      co_len
co_fall:                                ; FALL: seat, x16, y, (two more): moves, the angle stays
        call    co_pos
        jr      co_len
co_dmg:                                 ; DAMAGE: seat, (a byte), energy
        ld      a,(opbuf+3)
        ld      e,P_ENERGY
        call    co_put
        ld      a,1
        ld      (hud_dirty),a
        jr      co_len
co_death:                               ; DEATH: seat, kind: the tank is gone
        ld      a,b
        cp      SEATS
        jr      nc,co_len
        call    seat_v
        ld      de,P_FLAGS
        add     hl,de
        call    vget
        and     $FF-PF_ALIVE
        call    vput
        ld      a,1
        ld      (spr_dirty),a
        jr      co_len
co_fire:                                ; FIRE: seat, angle, (three more)
        ld      a,(opbuf+2)
        ld      e,P_ANGLE
        call    co_put
co_len: ld      a,c
        cp      $30
        jp      z,co_talk
        sub     $31
        ld      e,a
        ld      d,0
        ld      hl,co_len_t
        add     hl,de
        ld      e,(hl)
        jp      co_adv
co_talk:
        ld      a,b                     ; the balloon: the seat's name and its words on the HUD's top row
        cp      SEATS
        jr      nc,co_tk9
        ld      (t0),a
        call    seat_v
        ld      de,hbuf
        ld      b,8
co_tn:  call    vget
        or      a
        jr      nz,co_tn2
        ld      a,' '
co_tn2: ld      (de),a
        inc     de
        inc     hl
        djnz    co_tn
        ld      a,':'
        ld      (de),a
        inc     de
        ld      a,' '
        ld      (de),a
        inc     de
        ld      hl,(_ply_pc)
        ld      bc,SCRIPT_V+1
        add     hl,bc
        call    vget                    ; n
        ld      b,a
        cp      23
        jr      c,co_tn3
        ld      b,22
co_tn3: inc     hl
        ld      a,b
        or      a
        jr      z,co_tn5
co_tn4: call    vget
        ld      (de),a
        inc     de
        inc     hl
        djnz    co_tn4
co_tn5: ld      h,d                     ; spaces to 31 cells, a NUL
        ld      l,e
        ld      a,e
        sub     hbuf & $FF
        ld      b,a
        ld      a,31
        sub     b
        jr      c,co_tn7
        jr      z,co_tn7
        ld      b,a
co_tn6: ld      (hl),' '
        inc     hl
        djnz    co_tn6
co_tn7: ld      (hl),0
        ld      a,(t0)                  ; the seat's colour on black
        ld      e,a
        ld      d,0
        ld      hl,seat_col
        add     hl,de
        ld      a,(hl)
        rlca
        rlca
        rlca
        rlca
        or      1
        ld      c,a
        ld      hl,hbuf
        ld      de,0
        call    hud_at
        ld      a,120                   ; for two seconds
        ld      (talk_left),a
co_tk9: ld      hl,(_ply_pc)            ; (the length: seat, n, n text bytes: n is at script[pc + 1])
        inc     hl
        ld      de,SCRIPT_V
        add     hl,de
        call    vget
        add     a,2
        ld      e,a
        ld      d,0
        jp      co_ad2
co_adv: ld      d,0
co_ad2: ld      hl,(_ply_pc)
        add     hl,de
        ld      (_ply_pc),hl
        ret
co_len_t: defb  2, 3, 3, 6, 2, 5, 0, 0, 2, 5   ; 31h-3Ah (FLASH: a seat byte and the level)

; co_put: A = a byte for field E of seat B's record (nothing if B isn't a seat); sets spr_dirty
co_put: ld      d,a
        ld      a,b
        cp      SEATS
        ret     nc
        call    seat_v
        ld      a,d
        ld      d,0
        add     hl,de
        call    vput
        ld      a,1
        ld      (spr_dirty),a
        ret

; co_pos: seat B's x16 and y from opbuf[2..4]
co_pos: ld      a,b
        cp      SEATS
        ret     nc
        call    seat_v
        ld      de,P_X
        add     hl,de
        ld      a,(opbuf+2)
        call    vput
        inc     hl
        ld      a,(opbuf+3)
        call    vput
        inc     hl                      ; (P_Y follows P_X's two bytes)
        ld      a,(opbuf+4)
        call    vput
        ld      a,1
        ld      (spr_dirty),a
        ret

; c_fx: once a frame while a segment plays: what the ops changed is drawn (the sprites, the HUD), the
; flash is on for its frames (the screen blank, the backdrop white) and off again
c_fx:   ld      a,(flash_n)
        or      a
        jr      z,cf_off
        ld      a,(flash_on)
        or      a
        jr      nz,cf_dec
        inc     a
        ld      (flash_on),a
        ld      b,1                     ; R1: blank (the frame interrupt stays on)
        ld      a,$A0
        call    vreg
        ld      b,7                     ; R7: white
        ld      a,15
        call    vreg
cf_dec: ld      hl,flash_n
        dec     (hl)
        jr      cf_sd
cf_off: ld      a,(flash_on)
        or      a
        jr      z,cf_sd
        xor     a
        ld      (flash_on),a
        ld      b,1
        ld      a,$E0
        call    vreg
        ld      b,7
        ld      a,4
        call    vreg
cf_sd:  ld      a,(spr_dirty)
        or      a
        jr      z,cf_h
        xor     a
        ld      (spr_dirty),a
        call    sprites_update
cf_h:   ld      a,(hud_dirty)
        or      a
        ret     z
        xor     a
        ld      (hud_dirty),a
        jp      hud_update

; vreg: VDP register B = A
vreg:   push    af
        call    vlock
        call    vd
        pop     af
        out     (VDPC),a
        ld      a,b
        or      $80
        out     (VDPC),a
        call    vd
        jp      vfree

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
        call    c_fx                    ; what the ops changed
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
