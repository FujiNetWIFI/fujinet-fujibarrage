-- beam.lua -- on which CPU cycle of its line each kernel strobe is written:
-- RESP0/RESP1/RESM0/RESM1 and HMOVE, in frame BEAM_FRAME (counted by the
-- program's VSYNC). Cycles are from the CPU clock; the phase is set so that
-- line A's `stx GRP1` (the first store after its WSYNC: cycles 0-2) is
-- written on cycle 2. Then exit.
local target = tonumber(os.getenv("BEAM_FRAME") or "100")
local CLK = tonumber(os.getenv("A26_CLK") or "1193182")
local n = 0
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local cpu = manager.machine.devices[":maincpu"]
local ev, grp = {}, {}
local names = {[0x10] = "RESP0", [0x11] = "RESP1", [0x12] = "RESM0", [0x13] = "RESM1", [0x2A] = "HMOVE"}
local function cyc() return math.floor(manager.machine.time:as_double() * CLK + 0.5) end
_G._bt = sp:install_write_tap(0x0000, 0x003F, "beam", function(off, data, mask)
    local a = off & 0x3F
    if a == 0 and (data & 2) ~= 0 then
        n = n + 1
        if n == target + 1 then
            -- the phase: the most common (c - 2) mod 76 over the GRP1 stores at line starts
            local hist = {}
            for _, c in ipairs(grp) do local p = (c - 2) % 76; hist[p] = (hist[p] or 0) + 1 end
            local best, bn = 0, -1
            for p, k in pairs(hist) do if k > bn then best, bn = p, k end end
            for _, e in ipairs(ev) do
                local c = e[2] - best
                print(string.format("%-5s line %4d cycle %2d pc=%04X", e[1], c // 76, c % 76, e[3]))
            end
            manager.machine:exit()
        end
    end
    if n == target then
        local pc = cpu.state["PC"].value
        if a == 0x1C and data == 0 then grp[#grp + 1] = cyc() end
        if names[a] then ev[#ev + 1] = {names[a], cyc(), pc} end
    end
end)
