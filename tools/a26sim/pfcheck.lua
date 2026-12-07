-- pfcheck.lua -- the terrain test: the cycles each terrain request took
-- (the bank's MARKT stores, $2D start / $2E end) and, at frame
-- PFCHECK_FRAME, the six planes ($1800-$1AFF) into $PFCHECK_OUT. Then exit.
local target = tonumber(os.getenv("PFCHECK_FRAME") or "300")
local outp = os.getenv("PFCHECK_OUT") or "planes.bin"
local CLK = 1193182
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local t0, n = nil, 0
_G._pm = sp:install_write_tap(0x2D, 0x2E, "mark", function(off, data, mask)
    local t = manager.machine.time:as_double()
    if (off & 0x3F) == 0x2D then t0 = t
    elseif t0 then
        print(string.format("REQ %d: %.0f cycles", n, (t - t0) * CLK))
        n = n + 1
    end
end)
local frames = 0
_G._pf = emu.add_machine_frame_notifier(function()
    frames = frames + 1
    if frames == target then
        print(string.format("DBAD=%d PATHLEN=%d", sp:read_u8(tonumber(os.getenv("DBAD_ADDR") or "0x9B")), sp:read_u8(0x1F17) + 256 * sp:read_u8(0x1F18)))
        local f = io.open(outp, "wb")
        for a = 0x1800, 0x1AFF do f:write(string.char(sp:read_u8(a))) end
        f:close()
        manager.machine:exit()
    end
end)
