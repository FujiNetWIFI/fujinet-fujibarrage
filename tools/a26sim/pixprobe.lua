-- pixprobe.lua -- at the program's frame PIX_FRAME (its VSYNCs): MAME's
-- screen bitmap (raw 32-bit pixels) into PIX_OUT, the planes into
-- PIX_OUT.planes; the bitmap's size printed. Then exit.
local target = tonumber(os.getenv("PIX_FRAME") or "300")
local outp = os.getenv("PIX_OUT") or "pix.bin"
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local n = 0
_G._pixv = sp:install_write_tap(0x00, 0x00, "pixvsync", function(off, data, mask)
    if (data & 0x02) == 0 then return end
    n = n + 1
    if n == target then
        local s = manager.machine.screens[":screen"]
        local px, w, h = s:pixels()
        local f = io.open(outp, "wb"); f:write(px); f:close()
        f = io.open(outp .. ".planes", "wb")
        for a = 0x1800, 0x1AFF do f:write(string.char(sp:read_u8(a))) end
        f:close()
        local va = s.visible_area
        print(string.format("PIX %d x %d (%d bytes) visible %d,%d-%d,%d", w, h, #px, va.min_x, va.min_y, va.max_x, va.max_y))
        manager.machine:exit()
    end
end)
