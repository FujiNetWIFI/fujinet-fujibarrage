-- cycles.lua -- frame lengths in CPU cycles / 76 (no assumption about the
-- frame rate): a histogram of lines per frame from VSYNC to VSYNC.
if os.getenv("DRIVE_LUA") then dofile(os.getenv("DRIVE_LUA")) end
local cpu = manager.machine.devices[":maincpu"]
local clk = tonumber(os.getenv("A26_CLK") or "") or cpu.clock or 1193182  -- PAL: 1182298
local last, hist, first = nil, {}, {}
_G._cyv = cpu.spaces["program"]:install_write_tap(0x00, 0x00, "cyv", function(off, data)
    if (data & 2) == 0 then return end
    local t = manager.machine.time:as_double()
    if last then
        local l = (t - last) * clk / 76
        local k = math.floor(l + 0.5)
        hist[k] = (hist[k] or 0) + 1
        if #first < 6 then first[#first + 1] = string.format("%.2f", l) end
    end
    last = t
end)
_G._cys = emu.add_machine_stop_notifier(function()
    local ks = {}
    for k in pairs(hist) do ks[#ks + 1] = k end
    table.sort(ks)
    local o = {}
    for _, k in ipairs(ks) do o[#o + 1] = k .. ":" .. hist[k] end
    print(string.format("CYCLES clock %d: lines %s; first frames %s", clk, table.concat(o, " "), table.concat(first, " ")))
end)
