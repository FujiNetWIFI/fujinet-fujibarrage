-- latency.lua -- how long a map change takes to reach the screen: from the
-- decoder's PATHPOKE into a row's map bytes to the compose bank's next
-- PATHPOKE (or colour POKE) into that row's playfield entries. Taps the blit
-- port: BDL $1DF7, BDH $1DF8, BGO $1DFA (data = the transform).
--
--   DRIVE_LUA=.../live.lua A26_WANDER=1 LUA=latency tools/a26rig/rig.sh OUT SECS
if os.getenv("DRIVE_LUA") then dofile(os.getenv("DRIVE_LUA")) end
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local zp = dofile(os.getenv("A26_ZP") or "build/a26/zp.lua")
local FPS = 59.92
local bdl, bdh = 0, 0
local pending, lat, n, sum, worst = {}, {}, 0, 0, 0
local hist = {}
local function now() return manager.machine.time:as_double() end
_G._lat = sp:install_write_tap(0x1DF7, 0x1DFA, "lat", function(off, data)
    if off == 0x1DF7 then bdl = data return end
    if off == 0x1DF8 then bdh = data return end
    if off ~= 0x1DFA then return end
    if sp:read_u8(zp.MSCR) ~= 0x10 then pending = {} return end
    local dst = bdh * 256 + bdl
    local plane, b = dst >> 7, dst & 127
    if data == 15 and b == 6 then pending = {} return end       -- AINIT zeroes it all
    if data == 15 and b >= 83 and b <= 108 then                  -- map bytes
        local row = plane * 2 + ((b >= 96) and 1 or 0)
        if row <= 10 and not pending[row] then pending[row] = now() end
    elseif (data == 15 and b >= 6 and b < 72) or (data == 14 and plane == 1 and b >= 109 and b <= 119) then
        local row = (data == 15) and ((b - 6) // 6) or (b - 109)
        if pending[row] then
            local f = (now() - pending[row]) * FPS
            n, sum = n + 1, sum + f
            if f > worst then worst = f end
            local k = math.min(math.floor(f / 5) * 5, 120)
            hist[k] = (hist[k] or 0) + 1
            pending[row] = nil
        end
    end
end)
_G._lats = emu.add_machine_stop_notifier(function()
    local stale = 0
    for _, t in pairs(pending) do if now() - t > 2 then stale = stale + 1 end end
    local ks, o = {}, {}
    for k in pairs(hist) do ks[#ks + 1] = k end
    table.sort(ks)
    for _, k in ipairs(ks) do o[#o + 1] = string.format("%d+:%d", k, hist[k]) end
    print(string.format("LATENCY %d map changes on screen, mean %.1f frames, worst %.0f; rows stale >2 s at the end: %d; frames %s",
        n, n > 0 and sum / n or 0, worst, stale, table.concat(o, " ")))
end)
