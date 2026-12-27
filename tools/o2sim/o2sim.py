#!/usr/bin/env python3
"""o2sim.py -- run FujiBarrage for the O2 headless in MAME from a scenario.

    o2sim.py SCENARIO OUTDIR [IMAGE]

MAME's odyssey2 with the FujiNet cart device (`-cartslot fujinet`, grafted
by fujinet-firmware's pico/o2/emu/apply-mame.sh). SCENARIO is a file of
steps, one per line (# comments):

    wait N              N frames
    hold KEYS N         hold the stick (up down left right fire, joined by +)
                        for N frames, then let go for 4
    press KEYS          hold 4 frames, release 4
    type TEXT           type TEXT on the keyboard (0-9 A-Z ? . - * / = +; _ is
                        SPACE), each key held 4 frames, then 4 up
    key NAME [N]        one key, held N frames (4): a character above, or
                        SPACE YES NO CLR ENT
    snap NAME           a screenshot, OUTDIR/NAME.png
    burst NAME N        a screenshot every frame for N frames, NAME_000 ...
    burstkey NAME N KEY the same, with KEY held down throughout
    burststick NAME N KEYS  the same, with the stick held (as hold's KEYS)
    watch XRAM N [LEN]  for N frames, print external RAM XRAM (LEN bytes)
                        each time it changes: WATCH frame value ...
    xram ADDR [LEN]     print the console's external RAM
    iram ADDR [LEN]     print the 8048's internal RAM
    cart ADDR [LEN]     print the cart's program space ($400-$FFF)
    shot NAME           a screenshot, and with it the memory: RAM NAME frame
                        external $400-$7FF internal (cmd/o2check -check)
    log NAME N EVERY    the same every EVERYth frame of N: NAME_000 ...
    logstick NAME N EVERY KEYS  ...with the stick held
    record NAME EVERY   from here on, whatever the next steps do, the same
                        for four frames in each EVERY: NAME_<frame> (0: no
                        more); cmd/o2check -check
    reset [N]           the console's RESET key, held N frames (6)
    until XRAM V [N]    wait (at most N frames) until external RAM XRAM == V
    tap XRAM [LEN]      from here on, print each write to external RAM
                        XRAM..XRAM+LEN-1: TAP frame addr value
    vdc NAME            print the video chip's registers 00-BF: VDC NAME bytes
    vtap REG [LEN]      the same for the video chip's registers
    pc                  print the PC, PSW and A
    trace FILE N        the CPU's instructions for N frames into FILE (MAME's
                        debugger trace; needs O2SIM_DEBUG=1); -N: and go on
                        with the next step meanwhile
    xpoke XRAM V        write V into the console's external RAM
    ipoke ADDR V        write V into the 8048's internal RAM (the test hook)

An address may be a name of the listing O2SIM_LST.

O2SIM_MACHINE=videopac: the PAL console instead of the NTSC one.
O2SIM_FAST=1: unthrottled even against a live FujiNet (the cart's pushes then
run inside one write: no progress to see, but quick).
O2SIM_SHOTS=N: a snapshot every N frames, shot_<frame> (for picking screenshots).
O2SIM_PEEK=ADDR,LEN: with each shot of a burst, print the 8048's internal RAM
from ADDR (hex): SHOT name bytes ...
O2SIM_GO=1: on FujiNet Go Odyssey 2 Desktop's core, not in MAME (tools/o2go);
O2SIM_ROMS=DIR: with the console's own bios.rom and font.bin.
O2SIM_WAV=FILE: record the sound to FILE (tools/sndcheck.py reads it).

Offline unless O2SIM_FUJINET=host:port (then FUJINET_TCP points there); the
everyday fujinet-pc on 9995 is never used. Prints its lines prefixed so a
caller can grep; exits MAME hard (SIGKILL) if it outlives O2SIM_SECONDS.
"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
# O2SIM_MACHINE=videopac: the PAL G7000 (its lines are longer in CPU cycles)
MACHINE = os.environ.get("O2SIM_MACHINE", "odyssey2")
MAME = os.path.expanduser(os.environ.get("MAME", "~/Workspace/mame"))
KEYS = {"up": 0x01, "right": 0x02, "down": 0x04, "left": 0x08, "fire": 0x10}
# the keyboard: code = row x 8 + column (MAME's KEY.row bit column)
KBD = "0123456789\0\0_?LP+WERTUIOQSDFGHJKAZXCVBM.-*/=YN"
KBD_NAMED = {"SPACE": 12, "YES": 44, "NO": 45, "CLR": 46, "ENT": 47}


def keystep(code, n=4):
    return '{"key",%d,%d,%d}' % (code >> 3, 1 << (code & 7), n)

LUA = r"""
local steps = { %(steps)s }
local out = "%(out)s"
local frames, i, hold, holdleft, waitleft, untiladdr = 0, 1, 0, 0, 0, nil
local untilval, untilleft = 0, 0
local burstname, burstk, burstleft = "", 0, 0
local watchaddr, watchleft, watchlast, watchlen = 0, 0, "", 1
local tracestop, tracewaits = nil, false
local cpu = manager.machine.devices[":maincpu"]
local prog = cpu.spaces["program"]
local ram = nil
local joy = manager.machine.ioport.ports[":JOY.0"]
local fields = {}
for name, f in pairs(joy.fields) do fields[#fields + 1] = f end
local names = {}
local keyport = {}
for k = 0, 5 do keyport[k] = manager.machine.ioport.ports[":KEY." .. k] end
keyport[9] = manager.machine.ioport.ports[":RESET"]
local bgname, bgevery = "", 0
local keyheld = nil
local function setkey(port, mask, v)
  for _, f in pairs(keyport[port].fields) do
    if f.mask == mask then f:set_value(v) end
  end
end
local function setjoy(mask)
  for _, f in ipairs(fields) do
    local bit = f.mask
    f:set_value((mask & bit) ~= 0 and 1 or 0)
  end
end
local function xram(a)
  if ram == nil then
    local items = manager.machine.devices[":"].items
    for k, v in pairs(items) do
      if string.find(k, "m_ram") then ram = emu.item(v) end
    end
  end
  return ram and ram:read(a) or -1
end
local function dump(kind, a, n)
  local t = {}
  for k = 0, n - 1 do
    local v
    if kind == "xram" then v = xram(a + k)
    elseif kind == "iram" then v = cpu.spaces["data"]:read_u8(a + k)
    else v = prog:read_u8(a + k) end
    t[#t + 1] = string.format("%%02X", v)
  end
  print(string.format("PEEK %%s %%03X: %%s", kind, a, table.concat(t, " ")))
end
local shotevery = %(shotevery)d
local function dumpline(a, n)
  local t = {}
  for k = 0, n - 1 do t[#t + 1] = string.format("%%02X", cpu.spaces["data"]:read_u8(a + k)) end
  return table.concat(t, " ")
end
local logname, logk, logn, logevery = "", 0, 0, 1
local function hexes(space, a, n)
  local t = {}
  for k = 0, n - 1 do t[#t + 1] = string.format("%%02x", space:read_u8(a + k)) end
  return table.concat(t)
end
local function memshot(name)
  manager.machine.video:snapshot()
  names[#names + 1] = name
  local t = {}
  for k = 0, 127 do t[#t + 1] = string.format("%%02x", xram(k)) end
  print(string.format("RAM %%s %%d %%s %%s %%s", name, frames, table.concat(t), hexes(prog, 0x400, 0x400), hexes(cpu.spaces["data"], 0, 64)))
end
local function step()
  frames = frames + 1
  if shotevery > 0 and frames %% shotevery == 0 then
    manager.machine.video:snapshot()
    names[#names + 1] = string.format("shot_%%06d", frames)
  end
  if bgevery > 0 and frames %% bgevery < 4 then memshot(string.format("%%s_%%05d", bgname, frames)) end
  if frames > %(maxframes)d then print("O2SIM: out of frames"); manager.machine:exit(); return end
  if holdleft > 0 then
    holdleft = holdleft - 1
    if holdleft == 0 then
      setjoy(0)
      if keyheld then setkey(keyheld[1], keyheld[2], 0); keyheld = nil end
      waitleft = 4
    end
    return
  end
  if tracestop and frames >= tracestop then
    manager.machine.debugger:command("trace off,maincpu"); tracestop = nil
  end
  if tracestop and tracewaits then return end
  if waitleft > 0 then waitleft = waitleft - 1; return end
  if watchleft > 0 then
    local t = {}
    for k = 0, watchlen - 1 do t[#t + 1] = tostring(xram(watchaddr + k)) end
    local v = table.concat(t, " ")
    if v ~= watchlast then print(string.format("WATCH %%d %%s", frames, v)); watchlast = v end
    watchleft = watchleft - 1
    return
  end
  if logn > 0 then
    if logk %% logevery == 0 then memshot(string.format("%%s_%%03d", logname, logk)) end
    logk = logk + 1; logn = logn - 1
    if logn == 0 then setjoy(0) end
    return
  end
  if burstleft > 0 then
    manager.machine.video:snapshot()
    names[#names + 1] = string.format("%%s_%%03d", burstname, burstk)
    if %(peeklen)d > 0 then
      print("SHOT " .. names[#names] .. " " .. string.gsub(dumpline(%(peekat)d, %(peeklen)d), "^ ", ""))
    end
    burstk = burstk + 1; burstleft = burstleft - 1
    if burstleft == 0 then setjoy(0) end
    if burstleft == 0 and keyheld then setkey(keyheld[1], keyheld[2], 0); keyheld = nil end
    return
  end
  if untiladdr then
    if xram(untiladdr) == untilval or untilleft <= 0 then
      print(string.format("UNTIL %%03X = %%02X after %%d frames", untiladdr, xram(untiladdr), frames))
      untiladdr = nil
    else
      untilleft = untilleft - 1
      return
    end
  end
  while i <= #steps do
    local s = steps[i]; i = i + 1
    if s[1] == "wait" then waitleft = s[2]; return
    elseif s[1] == "hold" then setjoy(s[2]); holdleft = s[3]; return
    elseif s[1] == "key" then
      keyheld = {s[2], s[3]}; setkey(s[2], s[3], 1); holdleft = s[4]; return
    elseif s[1] == "snap" then
      manager.machine.video:snapshot(); names[#names + 1] = s[2]; waitleft = 1; return
    elseif s[1] == "shot" then memshot(s[2])
    elseif s[1] == "record" then bgname = s[2]; bgevery = s[3]
    elseif s[1] == "vdc" then
      for tag, dev in pairs(manager.machine.devices) do
        for name, idx in pairs(dev.items) do
          if string.find(name, "m_vdc.reg", 1, true) then
            local item, t = emu.item(idx), {}
            for k = 0, 0xBF do t[#t + 1] = string.format("%%02X", item:read(k)) end
            print("VDC " .. s[2] .. " " .. table.concat(t, " "))
          end
        end
      end
    elseif s[1] == "log" then
      logname = s[2]; logk = 0; logn = s[3]; logevery = s[4]; setjoy(s[5]); return
    elseif s[1] == "until" then untiladdr = s[2]; untilval = s[3]; untilleft = s[4]; return
    elseif s[1] == "burst" then burstname = s[2]; burstk = 0; burstleft = s[3]; return
    elseif s[1] == "burststick" then
      setjoy(s[4]); burstname = s[2]; burstk = 0; burstleft = s[3]; return
    elseif s[1] == "burstkey" then
      keyheld = {s[4], s[5]}; setkey(s[4], s[5], 1)
      burstname = s[2]; burstk = 0; burstleft = s[3]; return
    elseif s[1] == "tap" then
      local io = cpu.spaces["io"]
      local lo, hi = s[2], s[2] + s[3] - 1
      _G._o2taps = _G._o2taps or {}           -- each kept, or it's collected
      _G._o2taps[#_G._o2taps + 1] = io:install_write_tap(lo, hi, "o2tap" .. lo, function(offset, data, mask)
        if (cpu.state["P1"].value & s[4]) == 0 then
          print(string.format("TAP %%d %%02X %%02X", frames, offset, data))
        end
      end)
    elseif s[1] == "xpoke" then xram(0); if ram then ram:write(s[2], s[3]) end
    elseif s[1] == "ipoke" then cpu.spaces["data"]:write_u8(s[2], s[3])
    elseif s[1] == "trace" then
      manager.machine.debugger:command("trace " .. s[2] .. ",maincpu,noloop")
      tracestop = frames + math.abs(s[3])
      tracewaits = s[3] > 0
      if tracewaits then return end
    elseif s[1] == "watch" then watchaddr = s[2]; watchleft = s[3]; watchlen = s[4]; watchlast = ""; return
    elseif s[1] == "pc" then
      print(string.format("PC %%03X SP %%d A %%02X P1 %%02X P2 %%02X TC %%02X", cpu.state["PC"].value, cpu.state["SP"].value, cpu.state["A"].value, cpu.state["P1"].value, cpu.state["P2"].value, cpu.state["TC"].value))
    else dump(s[1], s[2], s[3]) end
  end
  if i > #steps then
    local f = io.open(out .. "/snaps.txt", "w"); f:write(table.concat(names, " ")); f:close()
    manager.machine:exit()
  end
end
_G._o2sim = emu.add_machine_frame_notifier(function()
  local ok, err = pcall(step)
  if not ok then print("O2SIM LUA ERROR: " .. tostring(err)); manager.machine:exit() end
end)
"""


def names(path):
    """The values in a Macroassembler AS listing's symbol table."""
    table = {}
    for name, val in re.findall(r"\b([A-Za-z_][A-Za-z_0-9]*)\s*:\s+([0-9A-F]+) [A-Z-] ", open(path, errors="ignore").read()):
        table.setdefault(name, int(val, 16))
    return table


SYMS = names(os.environ["O2SIM_LST"]) if os.environ.get("O2SIM_LST") else {}


def adr(text):
    return SYMS[text] if text in SYMS else int(text, 16)


def parse(path):
    steps = []
    for line in open(path):
        w = line.split("#")[0].split()
        if not w:
            continue
        if w[0] == "wait":
            steps.append('{"wait",%d}' % int(w[1]))
        elif w[0] in ("hold", "press"):
            mask = 0
            for k in w[1].split("+"):
                mask |= KEYS[k]
            n = int(w[2]) if w[0] == "hold" else 4
            steps.append('{"hold",%d,%d}' % (mask, n))
        elif w[0] == "type":
            for ch in w[1]:
                steps.append(keystep(KBD.index(ch.upper())))
        elif w[0] == "key":
            n = w[1].upper()
            steps.append(keystep(KBD_NAMED[n] if n in KBD_NAMED else KBD.index(n),
                                 int(w[2]) if len(w) > 2 else 4))
        elif w[0] == "snap":
            steps.append('{"snap","%s"}' % w[1])
        elif w[0] in ("xram", "iram", "cart"):
            n = int(w[2], 0) if len(w) > 2 else 1
            steps.append('{"%s",%d,%d}' % (w[0], adr(w[1]), n))
        elif w[0] == "burstkey":     # burstkey NAME N KEY: shots while KEY is held
            n = w[3].upper()
            code = KBD_NAMED[n] if n in KBD_NAMED else KBD.index(n)
            steps.append('{"burstkey","%s",%d,%d,%d}' % (w[1], int(w[2]), code >> 3, 1 << (code & 7)))
        elif w[0] == "burststick":
            mask = 0
            for k in w[3].split("+"):
                mask |= KEYS[k]
            steps.append('{"burststick","%s",%d,%d}' % (w[1], int(w[2]), mask))
        elif w[0] == "burst":
            steps.append('{"burst","%s",%d}' % (w[1], int(w[2])))
        elif w[0] == "vdc":
            steps.append('{"vdc","%s"}' % w[1])
        elif w[0] == "shot":
            steps.append('{"shot","%s"}' % w[1])
        elif w[0] in ("log", "logstick"):
            mask = 0
            for k in (w[4].split("+") if len(w) > 4 else []):
                mask |= KEYS[k]
            steps.append('{"log","%s",%d,%d,%d}' % (w[1], int(w[2]), int(w[3]), mask))
        elif w[0] == "tap":
            steps.append('{"tap",%d,%d,16}' % (adr(w[1]), int(w[2]) if len(w) > 2 else 1))
        elif w[0] == "vtap":
            steps.append('{"tap",%d,%d,8}' % (adr(w[1]), int(w[2]) if len(w) > 2 else 1))
        elif w[0] == "watch":
            steps.append('{"watch",%d,%d,%d}' % (adr(w[1]), int(w[2]), int(w[3]) if len(w) > 3 else 1))
        elif w[0] == "pc":
            steps.append('{"pc"}')
        elif w[0] == "record":
            steps.append('{"record","%s",%d}' % (w[1], int(w[2])))
        elif w[0] == "reset":
            steps.append('{"key",9,1,%d}' % (int(w[1]) if len(w) > 1 else 6))
        elif w[0] == "xpoke":
            steps.append('{"xpoke",%d,%d}' % (adr(w[1]), int(w[2], 0)))
        elif w[0] == "ipoke":
            steps.append('{"ipoke",%d,%d}' % (adr(w[1]), int(w[2], 16)))
        elif w[0] == "trace":
            steps.append('{"trace","%s",%d}' % (os.path.abspath(w[1]), int(w[2])))
        elif w[0] == "until":
            n = int(w[3]) if len(w) > 3 else 600
            steps.append('{"until",%d,%d,%d}' % (adr(w[1]), int(w[2], 0), n))
        else:
            sys.exit("o2sim: %s: unknown step %r" % (path, w[0]))
    return steps


def go(steps, out, image, secs):
    """The same steps on FujiNet Go Odyssey 2's core (tools/o2go/build.sh)."""
    cmd = ["timeout", "-s", "KILL", str(secs + 60), os.path.join(HERE, "..", "..", "build", "o2goplay"), image, out,
           os.environ.get("O2SIM_FUJINET") or "127.0.0.1:9", str(secs)]
    if MACHINE == "videopac":
        cmd.append("pal")
    if os.environ.get("O2SIM_FAST") or not os.environ.get("O2SIM_FUJINET"):
        cmd.append("fast")
    if os.environ.get("O2SIM_ROMS"):
        cmd += ["roms", os.environ["O2SIM_ROMS"]]
    lines = "".join(re.sub(r'[{}"]', "", step).replace(",", " ") + "\n" for step in steps)
    run = subprocess.run(cmd, input=lines, capture_output=True, text=True)
    print(run.stdout + run.stderr, end="")


def main(scen, out, image=None):
    image = os.path.abspath(image or os.path.join(HERE, "..", "..", "r2r", "o2", "barrage.bin"))
    out = os.path.abspath(out)
    os.makedirs(out, exist_ok=True)
    secs = int(os.environ.get("O2SIM_SECONDS", "120"))
    peek = os.environ.get("O2SIM_PEEK", "0,0").split(",")
    if os.environ.get("O2SIM_GO"):
        return go(parse(scen), out, image, secs)
    lua = LUA % {"peekat": int(peek[0], 16), "peeklen": int(peek[1]), "steps": ", ".join(parse(scen)), "out": out,
                 "maxframes": 60 * secs,
                 "shotevery": int(os.environ.get("O2SIM_SHOTS", "0"))}
    luafile = os.path.join(out, "scenario.lua")
    open(luafile, "w").write(lua)
    snapdir = os.path.join(out, "raw")
    subprocess.run(["rm", "-rf", snapdir, os.path.join(out, "snaps.txt")])
    live = os.environ.get("O2SIM_FUJINET")
    env = dict(os.environ, FUJINET_TCP=live or "127.0.0.1:9",
               SDL_VIDEODRIVER="dummy", SDL_AUDIODRIVER="dummy")
    cmd = ["timeout", "-s", "KILL", str(secs + 60),
           "./mame", MACHINE, "-cartslot", "fujinet", "-cart", image,
           "-video", "none", "-sound", "none",
           "-snapshot_directory", snapdir,
           "-cfg_directory", os.path.join(out, "cfg"),
           "-nvram_directory", os.path.join(out, "nvram"),
           "-autoboot_script", luafile, "-skip_gameinfo",
           # the host's own keyboard and joysticks out: a gamepad on this
           # machine read as the stick held LEFT, mid-scenario
           "-keyboardprovider", "none", "-joystickprovider", "none",
           "-mouseprovider", "none", "-lightgunprovider", "none"]
    if os.environ.get("O2SIM_DEBUG"):
        cmd += ["-debug", "-debugger", "none"]
    if os.environ.get("O2SIM_WAV"):
        cmd += ["-wavwrite", os.path.abspath(os.environ["O2SIM_WAV"])]
    if not live or os.environ.get("O2SIM_FAST"):
        cmd.append("-nothrottle")
    r = subprocess.run(cmd, capture_output=True, text=True, env=env, cwd=MAME)
    if os.environ.get("O2SIM_VERBOSE"):
        print(r.stdout, r.stderr)
    for line in (r.stdout + r.stderr).splitlines():
        if line.startswith(("PEEK", "UNTIL", "O2SIM", "PC ", "WATCH", "TAP", "SHOT", "RAM", "PROF", "VDC", "fujinet:")):
            print(line)
    names = []
    if os.path.exists(os.path.join(out, "snaps.txt")):
        names = open(os.path.join(out, "snaps.txt")).read().split()
    d = os.path.join(snapdir, MACHINE)
    shots = sorted(os.listdir(d), key=lambda n: (len(n), n)) if os.path.isdir(d) else []
    for n, f in zip(names, shots):
        os.replace(os.path.join(d, f), os.path.join(out, n + ".png"))
        print(os.path.join(out, n + ".png"))


if __name__ == "__main__":
    main(*sys.argv[1:4])
