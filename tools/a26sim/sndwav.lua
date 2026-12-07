-- sndwav.lua -- each sound in turn, for Checkpoint 2's WAVs (with MAME's
-- -wavwrite): once the TEST image's offline scene is done (XS_DONE), every
-- SND_LIST entry "name:kind:value:frames" (kind e: an effect, SNDE = value;
-- t: a tune, SNDT = value) plays for its frames, silence between; the
-- emulated time of each start goes to $SND_SCHED; then MAME exits.
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local zp = dofile(os.getenv("A26_ZP"))
local list = {}
for s in (os.getenv("SND_LIST") or ""):gmatch("[^,]+") do
    local nm, k, v, f = s:match("([%w_]+):(%a):(%d+):(%d+)")
    list[#list + 1] = { name = nm, kind = k, val = tonumber(v), frames = tonumber(f) }
end
local sched = io.open(os.getenv("SND_SCHED"), "w")
local i, left, gap = 0, 0, 0
_G._snd = emu.add_machine_frame_notifier(function()
    if sp:read_u8(zp["LARG"]) ~= 5 then return end
    if left > 0 then
        left = left - 1
        if left == 0 then
            sp:write_u8(zp["SNDE"], 0)
            sp:write_u8(zp["SNDT"], 0)
            gap = 30
        end
        return
    end
    if gap > 0 then gap = gap - 1 return end
    i = i + 1
    local e = list[i]
    if not e then
        sched:close()
        manager.machine:exit()
        return
    end
    if e.kind == "e" then
        sp:write_u8(zp["SNDE"], e.val)
    else
        sp:write_u8(zp["SNDT"], e.val)
        sp:write_u8(zp["SNDC"], 1)
    end
    sched:write(string.format("%s %.6f %d\n", e.name, manager.machine.time:as_double(), e.frames))
    left = e.frames
end)
