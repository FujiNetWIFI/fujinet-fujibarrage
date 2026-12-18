; stats.asm -- a STATS=1 build's counters (tools/zx/build.mk), read by the
; Go desktop's probe (tools/zxgo/zxprobe.c) through the map: never in a
; release. zs_ph says what the main program is doing (ZS_* in plat.h); the
; frame interrupt adds one to zs_hist[zs_ph] (isr.asm), so the histogram is
; where the frames' ends found it. play.c's H89_STATS sums live here too
; (not its log: the probe reads the sums each frame).
;
; They sit at 5D00h, under the program (a STATS=1 build starts at 5E00h: the
; BASIC loader's room, free once it runs). Nothing loads or clears them but
; zs_ph (plat_init): the probe reads differences.

        SECTION ZSTATS
        org     $5D00

        PUBLIC  _zs_ph, _zs_hist, _zs_cells, _zs_fire, _zs_fscan, _zs_req, _zs_lat, _zs_latmax
        PUBLIC  _zs_full, _zs_states, _zs_huds, _h89_seg_real, _h89_seg_frames, _h89_seg_n

_zs_ph:         defs    1       ; ZS_*
_zs_hist:       defs    2 * 12  ; frames ending in each (ZS_N)
_zs_cells:      defs    2       ; cells drawn
_zs_fire:       defs    2       ; cells fire_step marked again
_zs_fscan:      defs    2       ; fire_step's passes
_zs_req:        defs    2       ; card requests started (nstrans.c)
_zs_lat:        defs    2       ; their jiffies, start to reply, summed
_zs_latmax:     defs    1       ; the longest
_zs_full:       defs    2       ; frames the dirty list wasn't empty at the frame's end
_zs_states:     defs    2       ; states play_state took (main.c)
_zs_huds:       defs    2       ; whole HUDs (play.c hud)
_h89_seg_real:  defs    2       ; (play.c: the segments' jiffies,
_h89_seg_frames: defs   2       ;  their script frames,
_h89_seg_n:     defs    2       ;  how many)
