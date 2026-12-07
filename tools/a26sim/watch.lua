-- watch.lua -- zero-page cells (W_SHOW) logged on every frame they change (with live.lua: A26_EXTRA).
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local zp = dofile(os.getenv("A26_ZP"))
local names = {}
for s in (os.getenv("W_SHOW")):gmatch("[^,]+") do names[#names+1] = s end
local prev, f = "", 0
_G._watch = emu.add_machine_frame_notifier(function()
    f = f + 1
    local t = {}
    for _, k in ipairs(names) do t[#t+1] = string.format("%s=%02X", k, sp:read_u8(zp[k])) end
    local s = table.concat(t, " ")
    if s ~= prev then print(string.format("%5d %s", f, s)) prev = s end
    if os.getenv("W_FRAMES") and f > tonumber(os.getenv("W_FRAMES")) then manager.machine:exit() end
end)
