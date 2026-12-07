-- sprites.lua -- the bombers' shapes as the TIA shows them, line by line, in
-- every frame: from the GRP0/GRP1 writes (player 0 through VDELP0: what shows
-- changes when GRP1 is written). A bomber must be one run of lines, 12 tall
-- (13 while it crosses a seam), each shape row 2 lines (one may be 3).
--
--   DRIVE_LUA=.../live.lua A26_WANDER=1 LUA=sprites tools/a26rig/rig.sh OUT SECS
--
-- Counts only the arena's lines (A26_TOP..A26_BOT, from the VSYNC).
if os.getenv("DRIVE_LUA") then dofile(os.getenv("DRIVE_LUA")) end
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local LINE = (1 / 59.92) / 262
local TOP, BOT = tonumber(os.getenv("A26_TOP") or "46"), tonumber(os.getenv("A26_BOT") or "214")
local zp = dofile(os.getenv("A26_ZP") or "build/a26/zp.lua")
local t0, ev, arena, lastarena = nil, {}, false, false
local stat = { frames = 0, p0 = 0, p0x = 0, p0bad = 0, p1 = 0, p1x = 0, p1bad = 0 }
local shown = 0

local function runs(v)
    -- v[line] -> value; the bombers: maximal runs of non-zero lines
    local segs, cur = {}, nil
    for l = TOP, BOT do
        local x = v[l] or 0
        if x ~= 0 then
            if not cur then cur = { first = l, vals = {} }; segs[#segs + 1] = cur end
            cur.vals[#cur.vals + 1] = x
        else
            cur = nil
        end
    end
    return segs
end

local function judge(seg)
    -- run lengths of equal values; ok: 12 lines, or 13 with one 3-line row
    local rl, last, n = {}, nil, 0
    for _, x in ipairs(seg.vals) do
        if x == last then rl[#rl] = rl[#rl] + 1 else rl[#rl + 1] = 1 end
        last = x
    end
    local total, odd = #seg.vals, 0
    for _, r in ipairs(rl) do if r % 2 == 1 then odd = odd + 1 end end
    local ok = (total == 12 and odd == 0) or (total == 13 and odd == 1)
    return ok, total, table.concat(rl, ",")
end

local function frame_done()
    local p0, p1, new0, old0 = {}, {}, 0, 0
    local g1 = 0
    local line = 0
    for _, e in ipairs(ev) do
        local l = math.floor((e.t - t0) / LINE + 0.5)
        if e.r == 0 then new0 = e.v else old0 = new0; g1 = e.v end
        -- what each line shows: the registers as they stand at its start
        for k = line, l - 1 do p0[k] = p0[k] or nil end
        p0[l], p1[l] = old0, g1
        line = l
    end
    -- fill the lines between writes
    local c0, c1 = 0, 0
    for l = 0, 261 do
        if p0[l] ~= nil then c0 = p0[l] end
        if p1[l] ~= nil then c1 = p1[l] end
        p0[l], p1[l] = c0, c1
    end
    stat.frames = stat.frames + 1
    -- dead in play: player 0 must not be drawn
    local me = sp:read_u8(zp.MYSEAT)
    if sp:read_u8(zp.PHASE) == 2 and me < 4 and (sp:read_u8(zp.ALIVE) >> me) & 1 == 0 then
        stat.dead = (stat.dead or 0) + 1
        if #runs(p0) > 0 then stat.deadshown = (stat.deadshown or 0) + 1 end
    end
    for who, v in pairs({ p0 = p0, p1 = p1 }) do
        for _, seg in ipairs(runs(v)) do
            local ok, total, rl = judge(seg)
            stat[who] = stat[who] + 1
            if total == 13 then stat[who .. "x"] = stat[who .. "x"] + 1 end
            if not ok then
                stat[who .. "bad"] = stat[who .. "bad"] + 1
                if shown < 25 then
                    shown = shown + 1
                    print(string.format("BAD %s frame %d: line %d, %d lines, rows %s", who, stat.frames, seg.first, total, rl))
                end
            end
        end
    end
end

_G._spv = sp:install_write_tap(0x00, 0x00, "spv", function(off, data)
    if (data & 2) == 0 then return end
    local t = manager.machine.time:as_double()
    -- judge a frame only if the arena drew it and the one before (no blank
    -- first frame, no screen change under it)
    local now = sp:read_u8(zp.MSCR) == 0x10
    if t0 and arena and lastarena then frame_done() end
    lastarena, arena = arena, now
    t0, ev = t, {}
end)
_G._spg = sp:install_write_tap(0x1B, 0x1C, "spg", function(off, data)
    if t0 then ev[#ev + 1] = { t = manager.machine.time:as_double(), r = off - 0x1B, v = data } end
end)
_G._sps = emu.add_machine_stop_notifier(function()
    print(string.format("SPRITES frames %d | player 0: %d bombers, %d crossing a seam, %d bad | player 1: %d, %d crossing, %d bad | dead in play %d frames, drawn in %d",
        stat.frames, stat.p0, stat.p0x, stat.p0bad, stat.p1, stat.p1x, stat.p1bad, stat.dead or 0, stat.deadshown or 0))
end)
