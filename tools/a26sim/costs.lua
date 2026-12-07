-- costs.lua -- the worst cost (CPU cycles) of a few routines, live: the
-- decoder's DBYTE, the link's LINK step (by the request it found), the play
-- bank's whole hop, and the jobs hop. For the overscan's budgets.
--
--   DRIVE_LUA=.../live.lua LUA=costs tools/a26rig/rig.sh OUT SECS
if os.getenv("DRIVE_LUA") then dofile(os.getenv("DRIVE_LUA")) end
local HERE = os.getenv("HERE") or "."
local function addr(lst, pat)
    for line in io.lines(HERE .. "/build/a26/" .. lst) do
        local a = line:match("^%s*%d+/%s*(%x+) :.-" .. pat)
        if a then return tonumber(a, 16) end
    end
    error("not in " .. lst .. ": " .. pat)
end
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local zp = dofile(os.getenv("A26_ZP") or "build/a26/zp.lua")
local CLK = 1193182
local function now() return manager.machine.time:as_double() end
local bank, stat = 0, {}
local function note(k, cyc)
    local s = stat[k] or { n = 0, max = 0, sum = 0 }
    s.n, s.sum = s.n + 1, s.sum + cyc
    if cyc > s.max then s.max = cyc end
    stat[k] = s
end
-- a routine: bank, entry address, return address, and a kind function
local probes = {
    { b = 6, e = addr("netdec.lst", "DBYTE:%s"), r = addr("netdec.lst", "jsr%s+DBYTE") + 3,
      kind = function() return "dbyte" end },
    { b = 3, e = addr("net.lst", "LINK:%s"), r = addr("net.lst", "jsr%s+LINK") + 3,
      kind = function() return string.format("link%d", sp:read_u8(zp.LREQ)) end,
      post = function(k)   -- a WRITE launched: by its frames (KT3's mask)
          if sp:read_u8(zp.LREQ) == 1 and sp:read_u8(zp.LTMO) == 0 then
              return string.format("post%02X", sp:read_u8(zp.KT3)) end
          return k end },
}
for i, p in ipairs(probes) do
    _G["_pe" .. i] = sp:install_read_tap(p.e, p.e, "pe" .. i, function()
        if bank == p.b and not p.t then p.t, p.k = now(), p.kind() end
    end)
    _G["_pr" .. i] = sp:install_read_tap(p.r, p.r, "pr" .. i, function()
        if bank == p.b and p.t then
            local k = p.k
            if p.post and k ~= "link1" then k = p.post(k) end
            note(k, math.floor((now() - p.t) * CLK + 0.5)); p.t = nil
        end
    end)
end
local hop = {}
_G._cbank = sp:install_write_tap(0x1D80, 0x1D8F, "cbank", function(off)
    local nb = off - 0x1D80
    if hop.t and bank ~= nb then note("hop" .. bank, math.floor((now() - hop.t) * CLK + 0.5)) end
    hop.t = now()
    bank = nb
end)
_G._cstop = emu.add_machine_stop_notifier(function()
    local ks = {}
    for k in pairs(stat) do ks[#ks + 1] = k end
    table.sort(ks)
    for _, k in ipairs(ks) do
        local s = stat[k]
        print(string.format("COST %-8s n=%6d max=%5d cycles (%4.1f ticks) mean=%5.0f", k, s.n, s.max, s.max / 64, s.sum / s.n))
    end
end)
