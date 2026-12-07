-- count bank entries by MENT at each bank switch (writes to $1D80-$1D8F)
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local zp = dofile(os.getenv("A26_ZP"))
local cnt, n = {}, 0
_G._b = sp:install_write_tap(0x1D80, 0x1D8F, "bank", function(off, data, mask)
    local k = string.format("%d/%d", off - 0x1D80, sp:read_u8(zp["MENT"]))
    cnt[k] = (cnt[k] or 0) + 1
end)
_G._f = emu.add_machine_frame_notifier(function()
    n = n + 1
    if n % 600 == 0 then
        local t = {}
        for k, v in pairs(cnt) do t[#t + 1] = k .. "=" .. v end
        table.sort(t)
        print(string.format("[%ds] %s  RF=%02X", n // 60, table.concat(t, " "), sp:read_u8(zp["RFLAGS"])))
        cnt = {}
    end
end)
