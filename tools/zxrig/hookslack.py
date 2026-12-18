#!/usr/bin/env python3
"""hookslack.py TRACE MAP -- the frame interrupt's timing from a trace made with
ZX_PROF=1 ZX_PROF_CYC=1 (each line tagged with the CPU's total cycles): how far
into the frame the engine's hook (isr_frame) starts, how long it runs, how
much time is left before the next interrupt, the frames whose hook ran into
it, and the longest hooks split into the key scan, the draw queue, the C hook
and the sound (with the tiles and moves drawn).

    ZX_PROF=1 ZX_PROF_CYC=1 ZX_PROF_FROM=30 ZX_PROF_UNTIL=38 tools/zxrig/run.sh burst TAP
    python3 tools/zxrig/hookslack.py build/zxrig/burst/trace.log MAP"""
import collections
import re
import sys

trace, mapf = sys.argv[1], sys.argv[2]
addr = {}
for line in open(mapf):
    m = re.match(r'(\S+)\s*=\s*\$([0-9A-F]+)\s*;\s*addr', line)
    if m: addr[m.group(1)] = int(m.group(2), 16)
me = addr['main_engine']; hook = addr['isr_frame']; stop = addr['_NIRVANAP_ISR_STOP']
dqd = addr['dq_drain']; snd = addr['_snd_frame']; kbf = addr['kb_frame']
rows = []
cur = None
for line in open(trace):
    m = re.match(r'(\d+) ([0-9A-F]{4}):', line)
    if not m: continue
    cyc, pc = int(m.group(1)), int(m.group(2), 16)
    if pc == me:
        cur = {'entry': cyc}
        rows.append(cur)
    elif cur is not None:
        if pc == hook: cur['hook'] = cyc
        elif pc == stop: cur['end'] = cyc
frame = None
ent = [r['entry'] for r in rows]
d = [b - a for a, b in zip(ent, ent[1:])]
if d:
    frame = min(x for x in d if x > 60000)
print('frames %d, frame %d T; gaps (interrupts apart, in frames):' % (len(rows), frame), sorted(set(round(x / frame, 2) for x in d)))
worst = []
for r, nxt in zip(rows, ent[1:]):
    if 'hook' in r and 'end' in r:
        worst.append((nxt - r['end'] if nxt - r['entry'] < 1.5 * frame else None, r['end'] - r['hook'], r['hook'] - r['entry'], nxt - r['entry']))
ok = [w for w in worst if w[0] is not None]
ok.sort()
print('hook T: max %d mean %d; start after the interrupt %d' % (max(w[1] for w in worst), sum(w[1] for w in worst) / len(worst), worst[0][2]))
print('least slack before the next interrupt (T):', [w[0] for w in ok[:8]])
for w in worst:
    if w[3] > 1.5 * frame:
        print('MISSED: hook %d T, next interrupt %d T after this one' % (w[1], w[3]))
# the worst hooks, split: key scan, draw queue, the rest (C hook, sound)
fh = addr['_zx_frame_hook']; drawT = addr['asm_NIRVANAP_drawT']; rec = addr.get('dd_record')
parts = []
cur = None; phase = None; last = None; ntiles = 0; nrec = 0
for line in open(trace):
    m = re.match(r'(\d+) ([0-9A-F]{4}):', line)
    if not m: continue
    cyc, pc = int(m.group(1)), int(m.group(2), 16)
    if pc == hook:
        cur = collections.Counter(); phase = 'pre'; last = cyc; ntiles = 0; nrec = 0
        start = cyc
        continue
    if cur is None: continue
    if pc == kbf: cur[phase] += cyc - last; phase = 'kb'; last = cyc
    elif pc == dqd: cur[phase] += cyc - last; phase = 'dq'; last = cyc
    elif pc == fh: cur[phase] += cyc - last; phase = 'chook'; last = cyc
    elif pc == snd: cur[phase] += cyc - last; phase = 'snd'; last = cyc
    elif pc == drawT: ntiles += 1
    elif rec and pc == rec: nrec += 1
    elif pc == stop:
        cur[phase] += cyc - last
        parts.append((cyc - start, dict(cur), ntiles, nrec))
        cur = None
parts.sort(key=lambda p: -p[0])
for p in parts[:6]:
    print(p)
