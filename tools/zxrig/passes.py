#!/usr/bin/env python3
"""passes.py TRACE MAP [TOP] -- where a pass of the game's loop goes, from a trace
made with ZX_PROF=1 ZX_PROF_CYC=1 (each line tagged with the CPU's total cycles).

A pass runs from one call of frame_wait to the next. Every instruction's
T-states (the cycles to the next line) are charged to the program's side, by
function, grouped (net, sprites, tiles, hud, input, play, sound, wait: the
busy loop in frame_wait), or to the frame interrupt's hook (kb: the key scan,
dq: the draw queue with the engine's drawT/drawW it calls, snd: the C hook
and the sound). The engine's own work (sprites in the top border, the beam
race) is left out: it is the same every frame.

    ZX_PROF=1 ZX_PROF_CYC=1 ZX_PROF_FROM=40 ZX_PROF_UNTIL=46 tools/zxrig/run.sh walk TAP
    python3 tools/zxrig/passes.py build/zxrig/walk/trace.log MAP

Prints the passes a second (50 frames), the frames a pass took (a histogram),
T a pass by group, and the functions that cost most."""
import bisect
import collections
import re
import sys

trace, mapf = sys.argv[1], sys.argv[2]
top = int(sys.argv[3]) if len(sys.argv) > 3 else 25
addr = {}
syms = collections.defaultdict(list)
for line in open(mapf):
    m = re.match(r'(__NIRVANAP_(?:head|tail))\s*=\s*\$([0-9A-F]+)', line)
    if m:
        addr[m.group(1)] = int(m.group(2), 16)
    m = re.match(r'(\S+)\s*=\s*\$([0-9A-F]+)\s*;\s*addr,\s*\w+,\s*[^,]*,\s*[^,]+,\s*(\w+)', line)
    if not m:
        continue
    a = int(m.group(2), 16)
    addr[m.group(1)] = a
    if m.group(3).startswith("code") or m.group(3) in ("FARA", "FARB", "FARC", "NIRVANAP"):
        syms[a].append(m.group(1))
starts = sorted(syms)
ENG0, ENG1 = addr['__NIRVANAP_head'], addr['__NIRVANAP_tail']     # the engine
me, hook, stop = addr['main_engine'], addr['isr_frame'], addr['_NIRVANAP_ISR_STOP']
fw = addr['_frame_wait']
kbf, dqd, fh = addr['kb_frame'], addr['dq_drain'], addr['_zx_frame_hook']


def fn(pc):
    i = bisect.bisect_right(starts, pc) - 1
    if i < 0:
        return '?'
    k = syms[starts[i]][0]
    m = re.match(r'l_(.*)_\d+$', k)
    return (m.group(1) if m else k).lstrip('_')


GROUPS = [
    ('wait', r'^frame_wait$'),
    ('net', r'^(net_|nst_|ns_|ns[a-z]|nf_|step|send|resync|hello|drop|fn_|fuji_|network_|collect|request|'
            r'start_write|quiesce|jiffies|frame_end|add255|bus_|fujimail|mb_call)'),
    ('sprites', r'^(zx_bomber|bo_|bb_|bp_|bt_|bm_|rb_|un_|under|scr$|att$|at_file|mb_|mg_|mw_|zx_restore|zx_make|'
                r'zx_merge|zx_under|zx_spr|spr_|big_|make$|asm_NIRVANAP_draw)'),
    ('tiles', r'^(gfx_tile|put_tile|zx_dq|dq_put|dp_|zx_sprites_over|so_|zx_anim|an_|anim_|gfx_bomb)'),
    ('hud', r'^(hud|gfx_big_line|attrs4|put_char|put_cell|stats_draw|gfx_stat|gfx_number|zx_row|scr_at|attr_at|'
            r'gfx_round|nv_print|nv_paint|glyph_of|asm_NIRVANAP_(print|paint))'),
    ('input', r'^(input_|kb_|ks_|kf_)'),
    ('play', r'^(play_|try_dirs|toward|mv_|ex_|plat_seats|ps_|pt_|pf_|map_|is_flame|dirty|centre_tile|walk|'
             r'wk_|unit_step|bumped|ms_|us_|bp_|plat_)'),
    ('sound', r'^(snd_|zs_|sound)'),
    ('lib', r'^(l_|__|memcpy|memset|asm_memcpy|asm_memset|_?mem)'),
]


def group(f):
    for g, r in GROUPS:
        if re.match(r, f):
            return g
    return 'other'


passes = []          # (frames, Counter of groups, Counter of functions)
cur_g = cur_f = None
frames_in = 0
state = 'main'       # main, engine (the interrupt before the hook), hook, exit
hpart = None
last_cyc = last_pc = None
nframes = 0
hookfn = collections.Counter()


def charge(pc, t):
    global hpart
    if state == 'engine' or state == 'exit':
        return
    if cur_g is None:
        return
    if state == 'hook':
        cur_g['hook:' + hpart] += t
        hookfn[fn(pc)] += t
        return
    f = fn(pc)
    cur_g[group(f)] += t
    cur_f[f] += t


for line in open(trace):
    m = re.match(r'(\d+) ([0-9A-F]{4}):', line)
    if not m:
        continue
    cyc, pc = int(m.group(1)), int(m.group(2), 16)
    if last_pc is not None:
        charge(last_pc, cyc - last_cyc)
    if pc == me:
        state = 'engine'
        nframes += 1
        frames_in += 1
    elif pc == hook:
        state = 'hook'
        hpart = 'other'
    elif state == 'hook':
        if pc == kbf:
            hpart = 'kb'
        elif pc == dqd:
            hpart = 'dq'
        elif pc == fh:
            hpart = 'snd'
        elif pc == stop:
            state = 'exit'
    elif state == 'exit' and not (ENG0 <= pc < ENG1):
        state = 'main'
    if state == 'main' and pc == fw:
        if cur_g is not None:
            passes.append((frames_in, cur_g, cur_f))
        cur_g, cur_f = collections.Counter(), collections.Counter()
        frames_in = 0
    last_cyc, last_pc = cyc, pc

if not passes:
    sys.exit("passes.py: no whole pass in the trace")
n = len(passes)
nf = sum(p[0] for p in passes)
print("%d passes in %d frames: %.1f passes a second (at 50 frames)" % (n, nf, 50.0 * n / nf))
hist = collections.Counter(p[0] for p in passes)
print("frames a pass:", ", ".join("%d: %d" % (k, hist[k]) for k in sorted(hist)))
tot = collections.Counter()
fns = collections.Counter()
for _, g, f in passes:
    tot.update(g)
    fns.update(f)
all_t = sum(tot.values())
print("T a pass %d (the game's and the hook's; the engine's left out):" % (all_t // n))
for g, t in sorted(tot.items(), key=lambda x: -x[1]):
    print("  %-10s %6d  %5.1f%%" % (g, t // n, 100.0 * t / all_t))
print("the program's functions, T a pass:")
for f, t in fns.most_common(top):
    print("  %6d  %-24s %s" % (t // n, f, group(f)))
print("the hook's, T a pass:")
for f, t in hookfn.most_common(12):
    print("  %6d  %s" % (t // n, f))
# the longest passes, split
print("the longest passes (frames: group T):")
for fr, g, f in sorted(passes, key=lambda p: -sum(p[1].values()))[:6]:
    print("  %2d: %s" % (fr, ", ".join("%s %d" % (k, v) for k, v in g.most_common(6))))
    print("      %s" % ", ".join("%s %d" % (k, v) for k, v in f.most_common(8)))
