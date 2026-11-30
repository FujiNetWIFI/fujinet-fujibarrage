#!/usr/bin/env python3
"""prof.py MAP HIST -- colrun's `hist` (PC cycles) by routine: the labels of vfld.asm, the
harness and the Adam's ply/trk/ops, each routine up to the next of them."""
import re, sys, bisect
names = """fld_setup sty pick run_rd run_wr vrd3 vwr3 vwr1 c3_addr c3_look c3_get c3_put c3_del run_dec pop8
run_enc pix_addr off_field rcls run_apply fld_plot fld_swap fld_get fld_clear blind_run vspan cell_mask cellhl
full_next full_gen full_blind full_sky full_fire fld_ellipse erow mul8 fld_cols group iinit inext iload vrows
vrd1 c3_sweep fr_mark fr_test fr_loc fire_rows_clear col_of cell_blind vd start play_segment _c_op
_ply_reset _ply_step _ply_draw _ply_end setp adv ply_reset ply_step op o_end o_wait o_arc o_stop o_path o_flow
o_beam o_wind o_shake o_blast o_settle elen settle anim elargs ply_draw scale ply_end
_ops_beams_off xyat phead pleave ops_path pstep sext fcells fshow fend ops_flow fstep lplot bline boff ops_beam
bstep ops_step ops_seg_end ops_beams_off ops_reset
_trk_stop trk_reset trk_stop trk_load trk_step off on on_draw""".split()
syms = {}
for l in open(sys.argv[1]):
    m = re.match(r'(\S+)\s+= \$([0-9A-Fa-f]+)', l)
    if m and m.group(1) in names and int(m.group(2), 16) >= 0x8000:
        syms.setdefault(m.group(1), int(m.group(2), 16))
lst = sorted((a, n) for n, a in syms.items())
addrs = [a for a, _ in lst]
tot = {}
allc = 0
for l in open(sys.argv[2]):
    pc, c = l.split()
    pc, c = int(pc, 16), int(c)
    i = bisect.bisect_right(addrs, pc) - 1
    n = lst[i][1] if i >= 0 and pc >= 0x8000 else "ram/rom"
    tot[n] = tot.get(n, 0) + c
    allc += c
print("total %d cycles" % allc)
for n, c in sorted(tot.items(), key=lambda x: -x[1])[:22]:
    print("%-14s %10d %5.1f%%" % (n, c, 100 * c / allc))
