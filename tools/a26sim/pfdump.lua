-- pfdump.lua -- live.lua plus, at each snapshot, the arena as the planes hold
-- it: per row its map bytes, its odd-entry colour (RCB) and the 7 entries'
-- 40 playfield bits as text ('#' = set), for checking a snapshot.
dofile(os.getenv("A26_SIM") .. "/live.lua")
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local snaps = {}
for s in (os.getenv("A26_SNAPS") or ""):gmatch("[^,]+") do snaps[math.floor(tonumber(s) * 60)] = true end
local n = 0
local function pf(reg, e) return sp:read_u8(0x1800 + (reg >> 1) * 256 + (reg & 1) * 128 + 6 + e) end
local function bits(e)
    local t = {}
    local p0, p1, p2 = pf(0, e), pf(1, e), pf(2, e)
    local q0, q1, q2 = pf(3, e), pf(4, e), pf(5, e)
    local function put(v, order) for _, b in ipairs(order) do t[#t + 1] = ((v >> b) & 1) == 1 and "#" or "." end end
    put(p0, {4, 5, 6, 7}); put(p1, {7, 6, 5, 4, 3, 2, 1, 0}); put(p2, {0, 1, 2, 3, 4, 5, 6, 7})
    put(q0, {4, 5, 6, 7}); put(q1, {7, 6, 5, 4, 3, 2, 1, 0}); put(q2, {0, 1, 2, 3, 4, 5, 6, 7})
    return table.concat(t)
end
_G._pfd = emu.add_machine_frame_notifier(function()
    n = n + 1
    if not snaps[n] then return end
    print(string.format("PFDUMP frame %d", n))
    for r = 0, 10 do
        local a = 0x1800 + (r >> 1) * 128 + 83 + 13 * (r & 1)
        local m = {}
        for c = 0, 12 do m[#m + 1] = string.format("%X", sp:read_u8(a + c) % 32 % 16) end
        print(string.format("ROW %2d map %s RCB=%02X MASK=%02X", r, table.concat(m), sp:read_u8(0x1800 + 128 + 109 + r), sp:read_u8(0x1800 + 109 + r)))
        for e = 0, 6 do print(string.format("   e%d %s", e, bits(r * 7 + e))) end
    end
end)
