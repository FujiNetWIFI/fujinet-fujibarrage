-- units.lua -- what each compose unit and the jobs hop really cost, in CPU
-- cycles (max and count per kind), for compose.asm's UMIN budgets.
--
--   DRIVE_LUA=.../live.lua LUA=units tools/a26rig/rig.sh OUT SECS
--
-- Taps the instruction fetches at UNIT's entry and at the instruction after
-- `jsr UNIT` (only while bank 2 is switched in), and the bank switches into
-- and out of the jobs bank (7).
if os.getenv("DRIVE_LUA") then dofile(os.getenv("DRIVE_LUA")) end
local HERE = os.getenv("HERE") or "."
local function addr(lst, pat)
    for line in io.lines(HERE .. "/build/a26/" .. lst) do
        local a = line:match("^%s*%d+/%s*(%x+) :.-" .. pat)
        if a then return tonumber(a, 16) end
    end
    error("not in " .. lst .. ": " .. pat)
end
local UNIT = addr("compose.lst", "UNIT:%s+lda")
local BACK = addr("compose.lst", "jsr%s+UNIT") + 3
local cpu = manager.machine.devices[":maincpu"]
local sp = cpu.spaces["program"]
local zp = dofile(os.getenv("A26_ZP") or "build/a26/zp.lua")
local CLK = 1193182
local bank, t0, kind = 0, nil, nil
local stat = {}
local function note(k, cyc)
    local s = stat[k] or { n = 0, max = 0, sum = 0 }
    s.n, s.sum = s.n + 1, s.sum + cyc
    if cyc > s.max then s.max = cyc end
    stat[k] = s
end
local function now() return manager.machine.time:as_double() end
_G._ubank = sp:install_write_tap(0x1D80, 0x1D8F, "ubank", function(off, data, mask)
    local nb = off - 0x1D80
    if nb == 7 then _G._jt0 = now() end
    if bank == 7 and nb ~= 7 and _G._jt0 then note("jobs", math.floor((now() - _G._jt0) * CLK + 0.5)) end
    bank = nb
end)
_G._ufetch = sp:install_read_tap(UNIT, UNIT, "unit", function(off, data, mask)
    if bank ~= 2 or t0 then return end
    local crow, creg = sp:read_u8(zp.CROW), sp:read_u8(zp.CREG)
    kind = (crow == 0xFF) and "prelude" or (creg < 6 and "register" or "commit")
    if kind == "commit" then
        local m, c = sp:read_u8(zp.CMASK), 0
        while m > 0 do c = c + (m & 1); m = m >> 1 end
        kind = "commit" .. c
    end
    t0 = now()
end)
_G._uback = sp:install_read_tap(BACK, BACK, "back", function(off, data, mask)
    if bank ~= 2 or not t0 then return end
    local cyc = math.floor((now() - t0) * CLK + 0.5)
    if kind == "prelude" and sp:read_u8(zp.CROW) == 0xFF then kind = "idle" end
    note(kind, cyc)
    t0 = nil
end)
_G._ustop = emu.add_machine_stop_notifier(function()
    for _, k in ipairs({ "idle", "prelude", "register", "commit0", "commit1", "commit2", "commit3",
                         "commit4", "commit5", "commit6", "jobs" }) do
        local s = stat[k]
        if s then
            print(string.format("UNITS %-8s n=%5d max=%5d cycles (%4.1f ticks) mean=%5.0f", k, s.n, s.max, s.max / 64, s.sum / s.n))
        end
    end
end)
