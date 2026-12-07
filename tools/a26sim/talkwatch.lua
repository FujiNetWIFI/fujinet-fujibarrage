-- talkwatch.lua -- each phrase as it scrolls (with hw.lua: A26_MORE=talkwatch):
-- its length (TKL, as it started) and the last window drawn (TKS), which must
-- reach length - 12 unless the next phrase took the row first (INTERRUPTED);
-- a snapshot of the HUD at its last window (TW_SNAPS, default 6 in all).
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local zp = dofile(os.getenv("A26_ZP") or "build/a26/zp.lua")
local TKL, TKS = 0x1800 + 82, 0x1800 + 128 + 82
local SN = tonumber(os.getenv("TW_SNAPS") or "6")
local n, active, L, maxs, ended = 0, false, 0, 0, nil
local cnt = { phrases = 0, full = 0, cut = 0, inter = 0 }
local shots = 0
_G._tw = emu.add_machine_frame_notifier(function()
    n = n + 1
    local tkn = sp:read_u8(zp.TKN)
    if ended and n - ended.at > 3 then        -- (ended: did the next one take the row?)
        cnt[ended.kind] = cnt[ended.kind] + 1
        print(string.format("TALK f=%d: length %d, last window %d of %d %s", ended.at, ended.L, ended.s,
            math.max(0, ended.L - 12), ended.kind == "full" and "" or "CUT"))
        ended = nil
    end
    if ended and tkn ~= 0 and ended.kind == "cut" then ended.kind = "inter"; cnt.inter = cnt.inter + 1
        print(string.format("TALK f=%d: length %d, at window %d: the next phrase took the row", ended.at, ended.L, ended.s))
        ended = nil
    end
    if not active and tkn ~= 0 and tkn ~= 0xFF then
        active, L, maxs = true, sp:read_u8(TKL), sp:read_u8(TKS)
        cnt.phrases = cnt.phrases + 1
    end
    if not active then return end
    local s = sp:read_u8(TKS)
    if s > maxs and s <= 60 then maxs = s end
    if L > 12 and s == L - 12 and shots < SN then shots = shots + 1; manager.machine.video:snapshot() end
    if tkn == 0 or tkn == 0xFF then
        active = false
        local want = math.max(0, L - 12)
        ended = { at = n, L = L, s = maxs, kind = (L == 0 or maxs >= want) and "full" or "cut" }
    end
end)
_G._twstop = emu.add_machine_stop_notifier(function()
    print(string.format("TALKWATCH: %d phrases: %d shown to their end, %d cut, %d taken over by the next",
        cnt.phrases, cnt.full, cnt.cut, cnt.inter))
end)
