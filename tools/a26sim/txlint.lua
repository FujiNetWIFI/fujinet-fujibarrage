-- txlint.lua -- the cart's rule that no emulator keeps: NO MAILBOX STORE
-- WHILE A TRANSACTION IS OUT. The real cart's core1 latches a store at once,
-- but core0 renders rows and runs blits only when the transaction is done,
-- reading what is latched THEN (Stella drops such stores outright). So a
-- store between a launch (register FR_SEQ committed) and its ack (FNACKS =
-- that SEQ, plus the lag below) is a bug that only hardware shows.
--
-- CARTLAG_US: the ack shows only that many microseconds (emulated) after
-- MAME's instant one, as a real cart's round trip to its ESP32 takes; the
-- windows then reach the vblank and the next overscan, as they do on
-- hardware. Bank switches ($1D80-$1D8F) are not mailbox stores.
-- A summary every 600 frames and at the end: TXLINT n stores (pcs).
local sp = manager.machine.devices[":maincpu"].spaces["program"]
local cpu = manager.machine.devices[":maincpu"]
local LAG = (tonumber(os.getenv("CARTLAG_US") or "0") or 0) / 1e6
local armed, out, seq, acked_at, shown = nil, false, nil, nil, nil
local n, pcs, frames = 0, {}, 0
local launched, told = 0, 0
_G._txw = sp:install_write_tap(0x1D00, 0x1EFF, "txlint", function(off, data, mask)
    if off >= 0x1D80 and off <= 0x1D8F then return end
    if off < 0x1D80 then armed = off - 0x1D00 end
    if off == 0x1DFF and armed == 0x10 and not out then
        out, seq, acked_at = true, data, nil
        launched = manager.machine.time:as_double()
        return
    end
    if out then
        sp:read_u8(0x1F00)      -- (the cart may be done: its ack and the lag)
    end
    if out then
        n = n + 1
        local pc = cpu.state["PC"].value
        local bank = sp:read_u8(0x1F0E)
        local s = cpu.state["SP"].value & 0xFF
        local ret = sp:read_u8(0x101 + s) | (sp:read_u8(0x102 + s) << 8)
        local k = string.format("%02X:%04X<%04X", bank, pc, ret + 1)
        pcs[k] = (pcs[k] or 0) + 1
        if os.getenv("TXLINT_DEBUG") and told < 6 then
            told = told + 1
            print(string.format("TXLINT store %s %.2f ms after the launch (seq %02X, acks %02X, acked %s)", k,
                (manager.machine.time:as_double() - launched) * 1000, seq, sp:read_u8(0x1F00),
                acked_at and string.format("%.2f ms ago", (manager.machine.time:as_double() - acked_at) * 1000) or "no"))
        end
    end
end)
_G._txr = sp:install_read_tap(0x1F00, 0x1F00, "txlint_ack", function(off, data, mask)
    if out and data == seq then
        local now = manager.machine.time:as_double()
        if not acked_at then acked_at = now end
        if now - acked_at < LAG then return shown end
        out = false
        shown = data
        return nil
    end
    if not out then shown = data end
end)
local function report()
    local t = {}
    for k, v in pairs(pcs) do t[#t + 1] = k .. "x" .. v end
    table.sort(t)
    print(string.format("TXLINT %d stores while a transaction was out %s", n, table.concat(t, " ")))
end
_G._txf = emu.add_machine_frame_notifier(function()
    frames = frames + 1
    if frames % 600 == 0 then report() end
end)
_G._txs = emu.add_machine_stop_notifier(report)
