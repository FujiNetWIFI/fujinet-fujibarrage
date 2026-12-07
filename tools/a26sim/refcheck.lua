-- refcheck.lua -- the TEST image's offline scene (src/atari2600/test.asm):
-- when it says done (XST = 5), the planes go to $REF_OUT (768 bytes, then
-- the frames the segments took, 16-bit) and MAME exits. Meanwhile every
-- frame is checked for 262 lines (the VSYNC writes, by the CPU clock) and
-- for blits during the picture (the render guard). A26_ZP: build's zp.lua.
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local zp = dofile(os.getenv("A26_ZP"))
local out = os.getenv("REF_OUT") or "ref.bin"
local NLINES = tonumber(os.getenv("A26_LINES") or "262")
local CLK = (NLINES > 300) and 1182298 or 1193182
local LINE = 76 / CLK
local last, n, bad, guard, vis, done = nil, 0, 0, 0, false, 0
local hist = {}
local sw, lastsw, t0 = {}, {}, 0                -- (a bad frame's banks and timers, by line)
_G._rsw = sp:install_write_tap(0x1D80, 0x1D8F, "rbank", function(off, data, mask)
    sw[#sw + 1] = string.format("%d@%.0f", off - 0x1D80, (manager.machine.time:as_double() - t0) / LINE)
end)
_G._rtw = sp:install_write_tap(0x296, 0x296, "rtim", function(off, data, mask)
    sw[#sw + 1] = string.format("T%d@%.0f", data, (manager.machine.time:as_double() - t0) / LINE)
end)
_G._vs = sp:install_write_tap(0x00, 0x00, "vsync", function(off, data, mask)
    if (data & 0x02) == 0 then return end
    local t = manager.machine.time:as_double()
    lastsw, sw, t0 = sw, {}, t
    if last then
        local l = math.floor((t - last) / LINE + 0.5)
        if l ~= 3 and sp:read_u8(zp["LARG"]) > 0 then  -- (three VSYNC writes in a
            n = n + 1                                   --   row; the test's boot)
            hist[l] = (hist[l] or 0) + 1
            if l ~= NLINES then
                bad = bad + 1
                if bad <= 8 then
                    print(string.format("BADFRAME %d lines at frame %d XST %d MSCR %02X LF2 %02X RF %02X [%s]",
                        l, n, sp:read_u8(zp["LARG"]), sp:read_u8(zp["MSCR"]), sp:read_u8(zp["LF2"]),
                        sp:read_u8(zp["RFLAGS"]), table.concat(lastsw, " ")))
                end
            end
        end
    end
    last = t
end)
_G._vb = sp:install_write_tap(0x01, 0x01, "vblank", function(off, data, mask)
    vis = (data & 0x02) == 0
end)
_G._gd = sp:install_write_tap(0x1DF2, 0x1DFA, "planes", function(off, data, mask)
    if vis and (off == 0x1DFA or off == 0x1DF2) then guard = guard + 1 end
end)
_G._rf = emu.add_machine_frame_notifier(function()
    if sp:read_u8(zp["LARG"]) ~= 5 then return end
    done = done + 1
    if done < 3 then return end
    local f = io.open(out, "wb")
    for a = 0x1800, 0x1AFF do f:write(string.char(sp:read_u8(a))) end
    f:write(string.char(sp:read_u8(zp["LPOLL"]), sp:read_u8(zp["LPING"])))
    f:close()
    local keys, h = {}, {}
    for k in pairs(hist) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do h[#h + 1] = string.format("%d:%d", k, hist[k]) end
    print("LINES " .. table.concat(h, " "))
    print(string.format("FRAMES %d BAD %d GUARD %d", n, bad, guard))
    manager.machine:exit()
end)
