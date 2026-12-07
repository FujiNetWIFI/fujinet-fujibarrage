-- kcheck.lua -- the field as the TIA drew it, against the planes (with hw.lua:
-- A26_MORE=kcheck). Every KC_EVERY frames on the field (not loading, not a
-- blank picture): MAME's screen bitmap (176 wide; the field's 40 blocks of 4
-- pixels from x 8, its 80 rows of 2 lines from a y found by matching) is
-- compared with the planes' rows 0-79 as the last four pictures started (the
-- bitmap may be a few frames behind). A block all sky where the planes say dirt, or
-- all dirt where they say sky, is BAD (sprites are neither colour: ignored).
-- With no shot under way (the aim, the defence window), any other colour away
-- from every live tank is STRAY (a sprite where none should be). The first
-- KC_SNAPS bad frames save a snapshot and print the rows, the jobs, the tanks.
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local zp = dofile(os.getenv("A26_ZP") or "build/a26/zp.lua")
local EVERY = tonumber(os.getenv("KC_EVERY") or "4")
local SNAPS = tonumber(os.getenv("KC_SNAPS") or "3")
local W, X0 = 176, 8
local function z(k) return sp:read_u8(zp[k]) end
local nfr, checks, badf, strayf, shown, y0 = 0, 0, 0, 0, 0, nil
local ylock = nil
local hist = {}                 -- the field's planes at the last VSYNCs

local function grab()
    local t = {}
    for p = 0, 5 do
        for r = 0, 79 do t[p * 80 + r] = sp:read_u8(0x1800 + p * 128 + r) end
    end
    return t
end

local function bits(pl, r)
    local b, out = {}, {}
    for p = 0, 5 do b[p] = pl[p * 80 + r] end
    for half = 0, 1 do
        local p0, p1, p2 = b[half * 3], b[half * 3 + 1], b[half * 3 + 2]
        for _, k in ipairs({4, 5, 6, 7}) do out[#out + 1] = (p0 >> k) & 1 end
        for k = 7, 0, -1 do out[#out + 1] = (p1 >> k) & 1 end
        for k = 0, 7 do out[#out + 1] = (p2 >> k) & 1 end
    end
    return out
end

local function pix(px, x, y)
    local i = (y * W + x) * 4 + 1
    local a, b, c = px:byte(i, i + 2)
    return a | (b << 8) | (c << 16)
end

-- the field's colours and its first line: the y where pixel 1 of each block
-- best matches the planes (dirt = the commonest colour on dirt blocks)
local function calibrate(px, h, pl)
    local best
    for y = 8, math.min(60, h - 161) do
        local cnt, total = {}, 0
        for r = 0, 79, 8 do
            local bt = bits(pl, r)
            for c = 0, 39 do
                if bt[c + 1] == 1 then
                    local p = pix(px, X0 + 4 * c + 1, y + 2 * r)
                    cnt[p] = (cnt[p] or 0) + 1
                    total = total + 1
                end
            end
        end
        local dc, dn = nil, -1
        for k, v in pairs(cnt) do if v > dn then dc, dn = k, v end end
        local sc = 0
        for r = 0, 79, 4 do
            local bt = bits(pl, r)
            for c = 0, 39 do
                if (bt[c + 1] == 1) == (pix(px, X0 + 4 * c + 1, y + 2 * r) == dc) then sc = sc + 1 end
            end
        end
        if not best or sc > best[1] then best = {sc, y, dc} end
    end
    return best[2], best[3]
end

local function tanks()
    local t = {}
    for s = 0, 9 do
        local x, y = sp:read_u8(0x1800 + 3 * 128 + 114 + s), sp:read_u8(0x1800 + 4 * 128 + 114 + s)
        if (x & 0x80) ~= 0 and y <= 80 then t[#t + 1] = {s = s, x = x & 0x3F, y = y} end
    end
    return t
end

local function tkey(t)
    local k = {}
    for _, v in ipairs(t) do k[#k + 1] = v.s .. ":" .. v.x .. "," .. v.y end
    return table.concat(k, " ")
end

local function check(hent, steady)
    local pl, tk = hent.pl, hent.tk
    local s = manager.machine.screens[":screen"]
    local px, w, h = s:pixels()
    if w ~= W then return end
    local dirt, yc
    yc, dirt = calibrate(px, h, pl)   -- (y: found once, on a field with dirt to
    local nd = 0                      --   match, then kept: the top margin is fixed;
    for r = 0, 79, 8 do               --   a nearly empty field misplaces it)
        for _, b in ipairs(bits(pl, r)) do nd = nd + b end
    end
    if not ylock and nd >= 40 then ylock = yc end
    y0 = tonumber(os.getenv("KC_Y0") or "") or ylock or yc
    local skycnt = {}
    for r = 0, 79, 8 do
        local bt = bits(pl, r)
        for c = 0, 39 do
            if bt[c + 1] == 0 then
                local p = pix(px, X0 + 4 * c + 1, y0 + 2 * r)
                skycnt[p] = (skycnt[p] or 0) + 1
            end
        end
    end
    local sky, sn = nil, -1
    for k, v in pairs(skycnt) do if v > sn then sky, sn = k, v end end
    local bad, stray = {}, {}
    local quiet = steady and (z("PHASE") == 2 or z("PHASE") == 3) and (z("LF2") & 0x04) == 0
    for r = 0, 79 do
        local bt = bits(pl, r)
        for ln = 0, 1 do
            local y = y0 + 2 * r + ln
            for c = 0, 39 do
                local nd, ns = 0, 0
                for i = 0, 3 do
                    local p = pix(px, X0 + 4 * c + i, y)
                    if p == dirt then nd = nd + 1 elseif p == sky then ns = ns + 1
                    elseif quiet then
                        local near = false
                        for _, t in ipairs(tk) do
                            if c >= t.x - 3 and c <= t.x + 4 and r >= t.y - 5 and r <= math.max(t.y + 1, 3) then near = true end
                        end
                        if not near then stray[#stray + 1] = string.format("%d%s:%d", r, ln == 0 and "A" or "B", c) end
                    end
                end
                if bt[c + 1] == 1 and ns == 4 then bad[#bad + 1] = string.format("%d%s:%d", r, ln == 0 and "A" or "B", c) end
                if bt[c + 1] == 0 and nd == 4 then bad[#bad + 1] = string.format("%d%s:%d", r, ln == 0 and "A" or "B", c) end
            end
        end
    end
    return bad, stray
end

-- the planes and tanks as each picture starts (VBLANK off: the vblank's
-- writes are in), checked at the next VSYNC against the bitmap
local pic = false
_G._kcvb = sp:install_write_tap(0x01, 0x01, "kcvblank", function(off, data, mask)
    if (data & 0x02) ~= 0 then return end
    local rf = z("RFLAGS")          -- (RF_LOAD, or RF_JOBS outside a shot, or LF_JOBS2: blank)
    local field = z("MSCR") == 0x10 and (rf & 0x20) == 0 and (z("LF2") & 0x80) == 0
        and ((rf & 0x40) == 0 or z("PHASE") == 4)
    if field then
        local t = tanks()
        pic = {pl = grab(), tk = t, key = tkey(t)}
    else
        pic = false
    end
end)
_G._kcv = sp:install_write_tap(0x00, 0x00, "kcvsync", function(off, data, mask)
    if (data & 0x02) == 0 then return end
    nfr = nfr + 1
    table.insert(hist, 1, pic)
    pic = false
    hist[6] = nil
    if not hist[1] or nfr % EVERY ~= 0 or not hist[2] or not hist[3] or not hist[4] then return end
    checks = checks + 1
    if os.getenv("KC_LOG") and checks % 50 == 1 then
        print(string.format("KC f=%d y0=%s PHASE=%02X LF2=%02X RF=%02X tanks=%s", z("MFRAME"), tostring(y0), z("PHASE"), z("LF2"), z("RFLAGS"), hist[2].key))
    end
    local steady = hist[1].key == hist[2].key and hist[2].key == hist[3].key
    local b1, s1 = check(hist[1], steady)
    if not b1 then return end
    if #b1 == 0 and #s1 == 0 then return end
    for k = 2, 4 do                       -- (MAME's bitmap may be up to three pictures
        local b2, s2 = check(hist[k], steady) --   behind: its refresh drifts)
        if #b2 < #b1 then b1 = b2 end
        if #s2 < #s1 then s1 = s2 end
    end
    if #b1 > 0 then badf = badf + 1 end
    if #s1 > 0 then strayf = strayf + 1 end
    if (#b1 > 0 or #s1 > 0) and shown < SNAPS then
        shown = shown + 1
        local jobs = {}
        for i = 0, 11 do
            jobs[#jobs + 1] = string.format("%d/%02X/%02X", sp:read_u8(0x1800 + 128 + 102 + i),
                sp:read_u8(0x1800 + 2 * 128 + 102 + i), sp:read_u8(0x1800 + 3 * 128 + 102 + i))
        end
        jobs[#jobs + 1] = string.format("RF=%02X LF2=%02X", z("RFLAGS"), z("LF2"))
        local tt = {}
        for _, t in ipairs(tanks()) do tt[#tt + 1] = string.format("%d:%d,%d", t.s, t.x, t.y) end
        print(string.format("KCHECK f=%d y0=%d TURN=%02X PHASE=%02X bad=%d [%s] stray=%d [%s] SROW=%s tanks=%s",
            z("MFRAME"), y0, z("TURN"), z("PHASE"), #b1, table.concat(b1, " ", 1, math.min(#b1, 24)),
            #s1, table.concat(s1, " ", 1, math.min(#s1, 12)), table.concat(jobs, ","), table.concat(tt, " ")))
        manager.machine.video:snapshot()
        if os.getenv("KC_DUMP") and shown == 1 then  -- the bitmap, two pictures' planes, RAM
            local f0 = io.open(os.getenv("KC_DUMP") .. ".all", "wb")
            for a = 0x80, 0xFF do f0:write(string.char(sp:read_u8(a))) end
            for a = 0x1800, 0x1AFF do f0:write(string.char(sp:read_u8(a))) end
            f0:close()
            local px = manager.machine.screens[":screen"]:pixels()
            local f = io.open(os.getenv("KC_DUMP"), "wb"); f:write(px); f:close()
            for k = 1, 2 do
                f = io.open(os.getenv("KC_DUMP") .. ".p" .. k, "wb")
                for p = 0, 5 do for r = 0, 79 do f:write(string.char(hist[k].pl[p * 80 + r])) end end
                f:close()
            end
        end
    end
end)
_G._kcstop = emu.add_machine_stop_notifier(function()
    print(string.format("KCHECK: %d of %d checked field frames BAD, %d STRAY", badf, checks, strayf))
end)
